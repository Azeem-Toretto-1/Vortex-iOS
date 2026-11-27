import Foundation
import UIKit
import Combine

/// Coordinates URL input, clipboard pasting, authorized source analysis, and recent videos on Home.
@MainActor
final class HomeViewModel: ObservableObject {
    @Published var urlInput: String = ""
    @Published private(set) var isAnalyzing: Bool = false
    @Published private(set) var analysisResult: VideoAnalysisResult?
    @Published var selectedQuality: VideoQuality
    @Published private(set) var errorMessage: String?
    @Published private(set) var recentVideos: [VideoItem] = []
    @Published private(set) var activeDownloadsCount: Int = 0

    private let analyzer: VideoSourceAnalyzerProtocol
    private let downloadService: DownloadServiceProtocol
    private let mediaLibrary: MediaLibraryServiceProtocol
    private let settings: SettingsService
    private var cancellables = Set<AnyCancellable>()
    private var handledShareRequestIDs = Set<UUID>()

    init(
        analyzer: VideoSourceAnalyzerProtocol,
        downloadService: DownloadServiceProtocol,
        mediaLibrary: MediaLibraryServiceProtocol,
        settings: SettingsService
    ) {
        self.analyzer = analyzer
        self.downloadService = downloadService
        self.mediaLibrary = mediaLibrary
        self.settings = settings
        self.selectedQuality = settings.defaultQuality

        mediaLibrary.videosPublisher
            .map { Array($0.filter { !$0.isAudioOnly }.prefix(4)) }
            .assign(to: &$recentVideos)

        downloadService.tasksPublisher
            .map { $0.filter(\.isActive).count }
            .assign(to: &$activeDownloadsCount)
    }

    func pasteFromClipboard() {
        if let clipboardString = UIPasteboard.general.string {
            urlInput = clipboardString.trimmingCharacters(in: .whitespacesAndNewlines)
            errorMessage = nil
        }
    }

    func clearInput() {
        urlInput = ""
        analysisResult = nil
        errorMessage = nil
    }

    func analyzeURL() async {
        _ = await performAnalyzeURL()
    }

    @discardableResult
    private func performAnalyzeURL() async -> Result<VideoAnalysisResult, Error> {
        errorMessage = nil
        analysisResult = nil
        isAnalyzing = true
        defer { isAnalyzing = false }

        do {
            let result = try await analyzer.analyze(urlString: urlInput)
            analysisResult = result
            if result.availableQualities.contains(settings.defaultQuality) {
                selectedQuality = settings.defaultQuality
            } else if let first = result.availableQualities.first {
                selectedQuality = first
            }
            return .success(result)
        } catch {
            errorMessage = error.localizedDescription
            return .failure(error)
        }
    }

    @discardableResult
    func startDownload() -> Bool {
        guard let analysisResult, analysisResult.isDownloadEligible else { return false }
        let targetURL = analysisResult.downloadURL(for: selectedQuality)
        let isDuplicate = downloadService.tasks.contains {
            $0.isActive && $0.sourceURL == targetURL && $0.quality == selectedQuality
        }
        if isDuplicate {
            errorMessage = VortexError.duplicateDownload.localizedDescription
            return false
        }

        downloadService.enqueueDownload(from: analysisResult, quality: selectedQuality)
        self.analysisResult = nil
        self.urlInput = ""
        self.errorMessage = nil
        return true
    }

    func thumbnailURL(for video: VideoItem) -> URL? {
        mediaLibrary.thumbnailURL(for: video)
    }

    func handleIncomingSharedURL(_ url: URL) async {
        urlInput = url.absoluteString
        errorMessage = nil
        await analyzeURL()
    }

    func handlePendingShareRequest(
        _ request: VortexAppGroup.PendingShareRequest,
        baseDirectoryURL: URL? = nil
    ) async {
        guard !isAnalyzing else { return }
        guard handledShareRequestIDs.insert(request.id).inserted else { return }
        guard let url = SharedURLExtractor.validatedHTTPURL(from: request.urlString) else {
            VortexAppGroup.markRequestConsumed(id: request.id, baseDirectoryURL: baseDirectoryURL)
            return
        }

        urlInput = url.absoluteString
        let outcome = await performAnalyzeURL()

        switch outcome {
        case .success:
            VortexAppGroup.markRequestConsumed(id: request.id, baseDirectoryURL: baseDirectoryURL)
        case .failure(let error):
            if Self.isTransientAnalysisError(error) {
                // Keep request in App Group queue so it survives app termination.
                return
            }
            VortexAppGroup.markRequestConsumed(id: request.id, baseDirectoryURL: baseDirectoryURL)
        }
    }

    private static func isTransientAnalysisError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut,
                 .notConnectedToInternet,
                 .networkConnectionLost,
                 .cannotConnectToHost,
                 .dnsLookupFailed,
                 .cannotFindHost:
                return true
            default:
                return false
            }
        }
        if let vortexError = error as? VortexError {
            switch vortexError {
            case .networkTimeout, .serverUnavailable:
                return true
            case .httpError(let statusCode):
                return [408, 429, 500, 502, 503, 504].contains(statusCode)
            default:
                return false
            }
        }
        return false
    }
}
