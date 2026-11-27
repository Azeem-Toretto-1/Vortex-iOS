import XCTest
@testable import VORTEX

@MainActor
final class SettingsViewModelTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXSettingsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testClearPlaybackHistoryAndClearAllOfflineMedia() throws {
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: true)
        let progressStore = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)
        let sampleID = try XCTUnwrap(library.videos.first?.id)

        progressStore.saveProgress(videoID: sampleID, positionSeconds: 30, durationSeconds: 120, isCompleted: false)

        let viewModel = SettingsViewModel(
            settings: SettingsService(),
            storageService: LocalStorageService(),
            mediaLibrary: library,
            progressStore: progressStore,
            pendingShareBaseDirectoryURL: tempDirectoryURL
        )

        XCTAssertTrue(viewModel.hasSampleVideos)
        XCTAssertTrue(viewModel.hasPlaybackHistory)

        viewModel.clearPlaybackHistory()
        XCTAssertFalse(viewModel.hasPlaybackHistory)
        XCTAssertTrue(progressStore.records.isEmpty)

        viewModel.clearAllOfflineMedia()
        XCTAssertEqual(viewModel.totalVideosCount, 0)
        XCTAssertFalse(viewModel.hasSampleVideos)
    }

    func testClearDownloadHistoryPreservesActiveDownloadsAndLibraryMedia() async throws {
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: false)
        let sourceTempFile = tempDirectoryURL.appendingPathComponent("saved.mp4")
        try Data("mock-video".utf8).write(to: sourceTempFile)
        _ = try await library.importDownloadedFile(
            from: sourceTempFile,
            title: "Saved Video",
            sourceURL: URL(string: "https://example.com/saved.mp4")!,
            quality: .unknown
        )

        let store = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)
        store.saveTasks([
            DownloadTaskItem(
                title: "Active Transfer",
                sourceURL: URL(string: "https://example.com/active.mp4")!,
                quality: .unknown,
                state: .paused
            ),
            DownloadTaskItem(
                title: "Completed Transfer",
                sourceURL: URL(string: "https://example.com/saved.mp4")!,
                quality: .unknown,
                state: .completed,
                progress: 1.0
            )
        ])

        let downloadService = URLSessionDownloadService(
            mediaLibrary: library,
            settings: SettingsService(),
            storageService: LocalStorageService(),
            persistenceStore: store
        )

        let viewModel = SettingsViewModel(
            settings: SettingsService(),
            storageService: LocalStorageService(),
            mediaLibrary: library,
            downloadService: downloadService,
            pendingShareBaseDirectoryURL: tempDirectoryURL
        )

        XCTAssertTrue(viewModel.hasDownloadHistory)
        viewModel.clearDownloadHistory()

        XCTAssertFalse(viewModel.hasDownloadHistory)
        XCTAssertEqual(downloadService.tasks.count, 1)
        XCTAssertEqual(downloadService.tasks.first?.title, "Active Transfer")
        // Library video must remain untouched
        XCTAssertEqual(library.videos.count, 1)
        XCTAssertEqual(library.videos.first?.title, "Saved Video")
    }

    func testClearPendingSharedLinksRemovesAppGroupQueueWithoutAffectingLibrary() throws {
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: true)
        let sharedURL = try XCTUnwrap(URL(string: "https://example.com/shared.mp4"))
        VortexAppGroup.enqueuePendingURL(sharedURL, baseDirectoryURL: tempDirectoryURL)

        let viewModel = SettingsViewModel(
            settings: SettingsService(),
            storageService: LocalStorageService(),
            mediaLibrary: library,
            pendingShareBaseDirectoryURL: tempDirectoryURL
        )

        XCTAssertTrue(viewModel.hasPendingSharedLinks)
        viewModel.clearPendingSharedLinks()
        XCTAssertFalse(viewModel.hasPendingSharedLinks)
        XCTAssertTrue(VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL).isEmpty)
        XCTAssertFalse(library.videos.isEmpty)
    }

    func testClearAllOfflineMediaClearsCompletedLocalFileReferencesAndPreservesActiveDownloads() async throws {
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: false)
        let sourceTempFile = tempDirectoryURL.appendingPathComponent("clip.mp4")
        try Data("mock-video".utf8).write(to: sourceTempFile)
        let imported = try await library.importDownloadedFile(
            from: sourceTempFile,
            title: "Clip",
            sourceURL: URL(string: "https://example.com/clip.mp4")!,
            quality: .unknown
        )

        let store = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)
        store.saveTasks([
            DownloadTaskItem(
                title: "Active Transfer",
                sourceURL: URL(string: "https://example.com/active.mp4")!,
                quality: .unknown,
                state: .paused
            ),
            DownloadTaskItem(
                title: "Clip",
                sourceURL: URL(string: "https://example.com/clip.mp4")!,
                quality: .unknown,
                state: .completed,
                progress: 1.0,
                localFileName: imported.localFileName
            )
        ])

        let downloadService = URLSessionDownloadService(
            mediaLibrary: library,
            settings: SettingsService(),
            storageService: LocalStorageService(),
            persistenceStore: store
        )

        let viewModel = SettingsViewModel(
            settings: SettingsService(),
            storageService: LocalStorageService(),
            mediaLibrary: library,
            downloadService: downloadService,
            pendingShareBaseDirectoryURL: tempDirectoryURL
        )

        viewModel.clearAllOfflineMedia()

        XCTAssertTrue(library.videos.isEmpty)
        XCTAssertEqual(downloadService.tasks.count, 2)
        let active = downloadService.tasks.first { $0.title == "Active Transfer" }
        let completed = downloadService.tasks.first { $0.title == "Clip" }
        XCTAssertEqual(active?.state, .paused)
        XCTAssertEqual(completed?.state, .completed)
        XCTAssertNil(completed?.localFileName)
        XCTAssertNotNil(completed?.statusNotice)
    }

    func testSettingsServiceDefaultsAndPersistence() {
        let keys = [
            "vortex.settings.defaultQuality",
            "vortex.settings.wifiOnlyDownloads",
            "vortex.settings.autoPlayNext"
        ]
        let previousValues = Dictionary(uniqueKeysWithValues: keys.map { ($0, UserDefaults.standard.object(forKey: $0)) })
        defer {
            for (key, value) in previousValues {
                if let value {
                    UserDefaults.standard.set(value, forKey: key)
                } else {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
        }

        keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }

        let fresh = SettingsService()
        XCTAssertEqual(fresh.defaultQuality, .fullHD1080p)
        XCTAssertTrue(fresh.wifiOnlyDownloads)
        XCTAssertFalse(fresh.autoPlayNext)

        fresh.defaultQuality = .hd720p
        fresh.wifiOnlyDownloads = false
        fresh.autoPlayNext = true

        let reloaded = SettingsService()
        XCTAssertEqual(reloaded.defaultQuality, .hd720p)
        XCTAssertFalse(reloaded.wifiOnlyDownloads)
        XCTAssertTrue(reloaded.autoPlayNext)
    }
}
