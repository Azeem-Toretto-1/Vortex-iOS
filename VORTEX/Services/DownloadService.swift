import Foundation
import Combine

/// Contract for managing active, paused, and completed video downloads.
@MainActor
protocol DownloadServiceProtocol: AnyObject {
    var tasksPublisher: Published<[DownloadTaskItem]>.Publisher { get }
    var tasks: [DownloadTaskItem] { get }

    func enqueueDownload(from analysis: VideoAnalysisResult, quality: VideoQuality)
    func pauseDownload(id: UUID)
    func resumeDownload(id: UUID)
    func retryDownload(id: UUID)
    func cancelDownload(id: UUID)
    func clearCompleted()
    func clearCompletedLocalFileReferences()
}

/// Production-oriented `URLSession` & Background `URLSession` download manager.
/// Handles real `URLSessionDownloadTask` progress, pause/resume data, HTTP/storage validation,
/// and task persistence/restoration across app relaunches.
@MainActor
final class URLSessionDownloadService: NSObject, ObservableObject, DownloadServiceProtocol {
    static let backgroundIdentifier = "com.vortex.app.background-downloads"

    @Published private(set) var tasks: [DownloadTaskItem] = []
    var tasksPublisher: Published<[DownloadTaskItem]>.Publisher { $tasks }

    private let mediaLibrary: MediaLibraryServiceProtocol
    private let settings: SettingsService
    private let storageService: StorageServiceProtocol
    private let persistenceStore: DownloadPersistenceStore

    private var backgroundSession: URLSession?
    private var activeURLTasks: [Int: UUID] = [:]
    private var resumeDataStore: [UUID: Data] = [:]
    private var lastSampleTime: [UUID: Date] = [:]
    private var lastSampleBytes: [UUID: Int64] = [:]

    init(
        mediaLibrary: MediaLibraryServiceProtocol,
        settings: SettingsService,
        storageService: StorageServiceProtocol,
        persistenceStore: DownloadPersistenceStore = DownloadPersistenceStore()
    ) {
        self.mediaLibrary = mediaLibrary
        self.settings = settings
        self.storageService = storageService
        self.persistenceStore = persistenceStore
        self.tasks = persistenceStore.loadTasks()
        super.init()

        let config = URLSessionConfiguration.background(withIdentifier: Self.backgroundIdentifier)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.waitsForConnectivity = true
        self.backgroundSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)

        restoreOutstandingTasks()
    }

    func enqueueDownload(from analysis: VideoAnalysisResult, quality: VideoQuality) {
        guard analysis.isDownloadEligible else { return }
        let targetURL = analysis.downloadURL(for: quality)
        guard let scheme = targetURL.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return }
        let targetEstimatedSize = analysis.fileSize(for: quality)

        // Prevent duplicate active downloads for the same URL and quality.
        let alreadyActive = tasks.contains {
            $0.isActive && $0.sourceURL == targetURL && $0.quality == quality
        }
        guard !alreadyActive else { return }

        // Pre-flight storage check when estimated file size is available.
        if let estimatedBytes = targetEstimatedSize, estimatedBytes > 0 {
            let availableBytes = storageService.currentOverview().deviceAvailableBytes
            if availableBytes > 0 && estimatedBytes > availableBytes {
                let failedTask = DownloadTaskItem(
                    title: analysis.suggestedTitle,
                    sourceURL: targetURL,
                    quality: quality,
                    state: .failed,
                    totalBytes: estimatedBytes,
                    errorMessage: VortexError.insufficientStorage.localizedDescription
                )
                tasks.insert(failedTask, at: 0)
                persistTasks()
                return
            }
        }

        var taskItem = DownloadTaskItem(
            title: analysis.suggestedTitle,
            sourceURL: targetURL,
            quality: quality,
            state: .downloading,
            progress: 0,
            bytesWritten: 0,
            totalBytes: targetEstimatedSize ?? 0,
            speedBytesPerSecond: 0
        )

        guard let session = backgroundSession else { return }

        var request = URLRequest(url: targetURL)
        request.allowsExpensiveNetworkAccess = !settings.wifiOnlyDownloads

        let urlTask = session.downloadTask(with: request)
        urlTask.taskDescription = taskItem.id.uuidString
        taskItem.sessionTaskIdentifier = urlTask.taskIdentifier
        tasks.insert(taskItem, at: 0)
        lastSampleTime[taskItem.id] = Date()
        lastSampleBytes[taskItem.id] = 0
        activeURLTasks[urlTask.taskIdentifier] = taskItem.id

        persistTasks()
        urlTask.resume()
    }

    func pauseDownload(id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              tasks[index].state == .downloading else { return }

        let idString = id.uuidString
        guard let session = backgroundSession else {
            tasks[index].state = .paused
            tasks[index].speedBytesPerSecond = 0
            tasks[index].sessionTaskIdentifier = nil
            persistTasks()
            return
        }

        session.getAllTasks { [weak self] sessionTasks in
            let targetTask = sessionTasks
                .compactMap { $0 as? URLSessionDownloadTask }
                .first { $0.taskDescription == idString }
                ?? sessionTasks.first { $0.taskIdentifier == self?.tasks.first(where: { $0.id == id })?.sessionTaskIdentifier } as? URLSessionDownloadTask

            guard let downloadTask = targetTask else {
                Task { @MainActor in
                    guard let self, let idx = self.tasks.firstIndex(where: { $0.id == id }) else { return }
                    self.activeURLTasks = self.activeURLTasks.filter { $0.value != id }
                    self.tasks[idx].state = .paused
                    self.tasks[idx].speedBytesPerSecond = 0
                    self.tasks[idx].sessionTaskIdentifier = nil
                    self.persistTasks()
                }
                return
            }

            let matchedTaskIdentifier = downloadTask.taskIdentifier
            downloadTask.cancel { resumeData in
                Task { @MainActor in
                    guard let self else { return }
                    if let resumeData, !resumeData.isEmpty {
                        self.resumeDataStore[id] = resumeData
                    }
                    self.activeURLTasks.removeValue(forKey: matchedTaskIdentifier)
                    if let idx = self.tasks.firstIndex(where: { $0.id == id }) {
                        self.tasks[idx].state = .paused
                        self.tasks[idx].speedBytesPerSecond = 0
                        self.tasks[idx].sessionTaskIdentifier = nil
                        if resumeData == nil || resumeData?.isEmpty == true {
                            self.tasks[idx].statusNotice = "Server did not provide resume data. Resuming will restart from the beginning."
                        } else {
                            self.tasks[idx].statusNotice = nil
                        }
                        self.persistTasks()
                    }
                }
            }
        }
    }

    func resumeDownload(id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              tasks[index].state == .paused,
              let session = backgroundSession else { return }

        let urlTask: URLSessionDownloadTask
        if let resumeData = resumeDataStore.removeValue(forKey: id), !resumeData.isEmpty {
            urlTask = session.downloadTask(withResumeData: resumeData)
            tasks[index].statusNotice = nil
        } else {
            var request = URLRequest(url: tasks[index].sourceURL)
            request.allowsExpensiveNetworkAccess = !settings.wifiOnlyDownloads
            urlTask = session.downloadTask(with: request)
            tasks[index].progress = 0
            tasks[index].bytesWritten = 0
            tasks[index].statusNotice = "Resume data unavailable — restarting download from beginning."
        }

        urlTask.taskDescription = id.uuidString
        tasks[index].state = .downloading
        tasks[index].errorMessage = nil
        tasks[index].sessionTaskIdentifier = urlTask.taskIdentifier
        lastSampleTime[id] = Date()
        lastSampleBytes[id] = tasks[index].bytesWritten
        activeURLTasks[urlTask.taskIdentifier] = id

        persistTasks()
        urlTask.resume()
    }

    func retryDownload(id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              tasks[index].state == .failed,
              let session = backgroundSession else { return }

        resumeDataStore.removeValue(forKey: id)
        tasks[index].state = .downloading
        tasks[index].progress = 0
        tasks[index].bytesWritten = 0
        tasks[index].speedBytesPerSecond = 0
        tasks[index].errorMessage = nil
        tasks[index].statusNotice = nil

        lastSampleTime[id] = Date()
        lastSampleBytes[id] = 0

        var request = URLRequest(url: tasks[index].sourceURL)
        request.allowsExpensiveNetworkAccess = !settings.wifiOnlyDownloads

        let urlTask = session.downloadTask(with: request)
        urlTask.taskDescription = id.uuidString
        tasks[index].sessionTaskIdentifier = urlTask.taskIdentifier
        activeURLTasks[urlTask.taskIdentifier] = id

        persistTasks()
        urlTask.resume()
    }

    func cancelDownload(id: UUID) {
        let idString = id.uuidString
        let knownTaskIdentifier = activeURLTasks.first(where: { $0.value == id })?.key
        backgroundSession?.getAllTasks { sessionTasks in
            for task in sessionTasks {
                if task.taskDescription == idString || (knownTaskIdentifier != nil && task.taskIdentifier == knownTaskIdentifier) {
                    task.cancel()
                }
            }
        }
        activeURLTasks = activeURLTasks.filter { $0.value != id }

        resumeDataStore.removeValue(forKey: id)
        lastSampleTime.removeValue(forKey: id)
        lastSampleBytes.removeValue(forKey: id)
        tasks.removeAll { $0.id == id }
        persistTasks()
    }

    func clearCompleted() {
        tasks.removeAll { $0.state == .completed || $0.state == .cancelled || $0.state == .failed }
        persistTasks()
    }

    func clearCompletedLocalFileReferences() {
        var didModify = false
        for index in tasks.indices where tasks[index].state == .completed {
            if tasks[index].localFileName != nil {
                tasks[index].localFileName = nil
                tasks[index].statusNotice = "Media file removed from Offline Library."
                didModify = true
            }
        }
        if didModify {
            persistTasks()
        }
    }

    // MARK: - Restoration & Helpers

    private func restoreOutstandingTasks() {
        guard let session = backgroundSession else { return }
        session.getAllTasks { [weak self] sessionTasks in
            let downloadTasks = sessionTasks.compactMap { $0 as? URLSessionDownloadTask }
            Task { @MainActor in
                guard let self else { return }
                var matchedTaskIDs = Set<UUID>()

                for urlTask in downloadTasks {
                    let matchedIndex = self.tasks.firstIndex { item in
                        item.isActive && (
                            (urlTask.taskDescription != nil && urlTask.taskDescription == item.id.uuidString) ||
                            item.sessionTaskIdentifier == urlTask.taskIdentifier ||
                            item.sourceURL == urlTask.originalRequest?.url
                        )
                    }

                    if let idx = matchedIndex {
                        let itemID = self.tasks[idx].id
                        matchedTaskIDs.insert(itemID)
                        self.activeURLTasks[urlTask.taskIdentifier] = itemID
                        self.tasks[idx].sessionTaskIdentifier = urlTask.taskIdentifier
                        if urlTask.state == .running {
                            self.tasks[idx].state = .downloading
                        } else if urlTask.state == .suspended {
                            self.tasks[idx].state = .paused
                        }
                    }
                }

                // Mark any previously downloading task absent from the background session as paused.
                for idx in self.tasks.indices {
                    if self.tasks[idx].state == .downloading && !matchedTaskIDs.contains(self.tasks[idx].id) {
                        self.tasks[idx].state = .paused
                        self.tasks[idx].speedBytesPerSecond = 0
                        self.tasks[idx].sessionTaskIdentifier = nil
                        self.tasks[idx].statusNotice = "Download was interrupted. Tap Resume to continue."
                    }
                }

                self.persistTasks()
            }
        }
    }

    private func resolveTaskID(taskIdentifier: Int, taskDescription: String?, removeMapping: Bool) -> UUID? {
        if removeMapping, let mapped = activeURLTasks.removeValue(forKey: taskIdentifier) {
            return mapped
        }
        if !removeMapping, let mapped = activeURLTasks[taskIdentifier] {
            return mapped
        }
        if let taskDescription, let uuid = UUID(uuidString: taskDescription) {
            if !removeMapping {
                activeURLTasks[taskIdentifier] = uuid
            }
            return uuid
        }
        return nil
    }

    private func persistTasks() {
        persistenceStore.saveTasks(tasks)
    }

    private nonisolated static func mapDownloadError(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteOutOfSpaceError {
            return VortexError.insufficientStorage.localizedDescription
        }
        if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOSPC) {
            return VortexError.insufficientStorage.localizedDescription
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotWriteToFile:
                return VortexError.insufficientStorage.localizedDescription
            case .notConnectedToInternet, .networkConnectionLost:
                return VortexError.serverUnavailable("Network connection was lost during download.").localizedDescription
            case .timedOut:
                return VortexError.networkTimeout.localizedDescription
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return VortexError.serverUnavailable("Unable to reach the media server.").localizedDescription
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}

// MARK: - URLSessionDownloadDelegate

extension URLSessionDownloadService: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskIdentifier = downloadTask.taskIdentifier
        let taskDescription = downloadTask.taskDescription
        Task { @MainActor in
            guard let id = resolveTaskID(taskIdentifier: taskIdentifier, taskDescription: taskDescription, removeMapping: false),
                  let index = tasks.firstIndex(where: { $0.id == id }) else { return }

            let now = Date()
            let previousTime = lastSampleTime[id] ?? now
            let previousBytes = lastSampleBytes[id] ?? totalBytesWritten
            let elapsed = now.timeIntervalSince(previousTime)

            if elapsed >= 0.5 {
                let speed = Double(max(0, totalBytesWritten - previousBytes)) / elapsed
                tasks[index].speedBytesPerSecond = speed
                lastSampleTime[id] = now
                lastSampleBytes[id] = totalBytesWritten
            }

            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : tasks[index].totalBytes
            let progress = expected > 0 ? min(1.0, Double(totalBytesWritten) / Double(expected)) : 0

            tasks[index].bytesWritten = totalBytesWritten
            tasks[index].totalBytes = expected
            tasks[index].progress = progress
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskIdentifier = downloadTask.taskIdentifier
        let taskDescription = downloadTask.taskDescription
        let httpResponse = downloadTask.response as? HTTPURLResponse
        let ext = downloadTask.originalRequest?.url?.pathExtension
        let safeExt = (ext?.isEmpty == false ? ext : nil) ?? "mp4"

        let tempCopyURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(safeExt)

        var transferError: Error?
        do {
            try FileManager.default.moveItem(at: location, to: tempCopyURL)
        } catch {
            do {
                try FileManager.default.copyItem(at: location, to: tempCopyURL)
            } catch {
                transferError = error
            }
        }

        Task { @MainActor in
            guard let id = resolveTaskID(taskIdentifier: taskIdentifier, taskDescription: taskDescription, removeMapping: true),
                  let index = tasks.firstIndex(where: { $0.id == id }) else {
                try? FileManager.default.removeItem(at: tempCopyURL)
                return
            }

            tasks[index].sessionTaskIdentifier = nil

            if let transferError {
                try? FileManager.default.removeItem(at: tempCopyURL)
                tasks[index].state = .failed
                tasks[index].speedBytesPerSecond = 0
                tasks[index].errorMessage = Self.mapDownloadError(transferError)
                persistTasks()
                return
            }

            if let httpResponse, !(200...299).contains(httpResponse.statusCode) {
                try? FileManager.default.removeItem(at: tempCopyURL)
                tasks[index].state = .failed
                tasks[index].speedBytesPerSecond = 0
                tasks[index].errorMessage = VortexError.httpError(statusCode: httpResponse.statusCode).localizedDescription
                persistTasks()
                return
            }

            if let rawType = httpResponse?.value(forHTTPHeaderField: "Content-Type")?.lowercased() {
                let mime = rawType.split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? rawType
                if mime.hasPrefix("text/") || mime == "application/json" {
                    try? FileManager.default.removeItem(at: tempCopyURL)
                    tasks[index].state = .failed
                    tasks[index].speedBytesPerSecond = 0
                    tasks[index].errorMessage = VortexError.unsupportedSource(
                        "Invalid media response (\(mime)) received from server."
                    ).localizedDescription
                    persistTasks()
                    return
                }
            }

            let taskItem = tasks[index]
            do {
                let imported = try await mediaLibrary.importDownloadedFile(
                    from: tempCopyURL,
                    title: taskItem.title,
                    sourceURL: taskItem.sourceURL,
                    quality: taskItem.quality
                )
                tasks[index].state = .completed
                tasks[index].progress = 1.0
                tasks[index].bytesWritten = imported.fileSizeBytes
                tasks[index].totalBytes = imported.fileSizeBytes
                tasks[index].localFileName = imported.localFileName
                tasks[index].speedBytesPerSecond = 0
                tasks[index].statusNotice = nil
                tasks[index].completedAt = Date()
            } catch {
                try? FileManager.default.removeItem(at: tempCopyURL)
                tasks[index].state = .failed
                tasks[index].speedBytesPerSecond = 0
                tasks[index].errorMessage = Self.mapDownloadError(error)
            }
            persistTasks()
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return
        }

        let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        let taskIdentifier = task.taskIdentifier
        let taskDescription = task.taskDescription

        Task { @MainActor in
            guard let id = resolveTaskID(taskIdentifier: taskIdentifier, taskDescription: taskDescription, removeMapping: true),
                  let index = tasks.firstIndex(where: { $0.id == id }) else { return }

            if let resumeData, !resumeData.isEmpty {
                resumeDataStore[id] = resumeData
            }
            tasks[index].sessionTaskIdentifier = nil
            tasks[index].state = .failed
            tasks[index].speedBytesPerSecond = 0
            tasks[index].errorMessage = Self.mapDownloadError(error)
            persistTasks()
        }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        guard let identifier = session.configuration.identifier else { return }
        Task { @MainActor in
            if let completionHandler = VortexAppDelegate.consumeBackgroundCompletionHandler(for: identifier) {
                completionHandler()
            }
        }
    }
}
