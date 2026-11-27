import XCTest
@testable import VORTEX

@MainActor
final class DownloadServiceTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXDownloadServiceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testDuplicateEnqueueIsIgnoredAndCancelRemovesTask() throws {
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: false)
        let store = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)
        let service = URLSessionDownloadService(
            mediaLibrary: library,
            settings: SettingsService(),
            storageService: LocalStorageService(),
            persistenceStore: store
        )

        let mediaURL = try XCTUnwrap(URL(string: "https://example.com/sample-clip.mp4"))
        let analysis = VideoAnalysisResult(
            sourceURL: mediaURL,
            platformName: "Direct Media",
            suggestedTitle: "Sample Clip",
            hostDisplayName: "example.com",
            availableQualities: [.unknown],
            isDownloadEligible: true,
            isDirectMediaFile: true,
            authorizationNote: "Direct media"
        )

        service.enqueueDownload(from: analysis, quality: .unknown)
        XCTAssertEqual(service.tasks.count, 1)

        // Enqueueing the same URL and quality while active must not create a duplicate
        service.enqueueDownload(from: analysis, quality: .unknown)
        XCTAssertEqual(service.tasks.count, 1)

        let taskID = try XCTUnwrap(service.tasks.first?.id)
        service.cancelDownload(id: taskID)
        XCTAssertTrue(service.tasks.isEmpty)
    }

    func testClearCompletedPreservesActiveTasksAndRemovesFinishedTasks() throws {
        let url1 = try XCTUnwrap(URL(string: "https://example.com/active.mp4"))
        let url2 = try XCTUnwrap(URL(string: "https://example.com/done.mp4"))

        let store = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)
        store.saveTasks([
            DownloadTaskItem(title: "Active", sourceURL: url1, quality: .unknown, state: .paused),
            DownloadTaskItem(title: "Done", sourceURL: url2, quality: .unknown, state: .completed, progress: 1.0)
        ])

        let library = LocalMediaLibraryService(baseDirectoryURL: tempDirectoryURL, seedSamplesIfEmpty: false)
        let service = URLSessionDownloadService(
            mediaLibrary: library,
            settings: SettingsService(),
            storageService: LocalStorageService(),
            persistenceStore: store
        )

        XCTAssertEqual(service.tasks.count, 2)
        service.clearCompleted()
        XCTAssertEqual(service.tasks.count, 1)
        XCTAssertEqual(service.tasks.first?.title, "Active")
    }
}
