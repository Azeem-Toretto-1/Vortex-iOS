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
            progressStore: progressStore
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
}
