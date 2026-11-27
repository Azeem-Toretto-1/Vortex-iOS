import XCTest
@testable import VORTEX

final class DownloadPersistenceStoreTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXDownloadStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testSaveAndLoadTasksPersistsMetadataAcrossInstances() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/media/sample.mp4"))
        let store = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)

        let task = DownloadTaskItem(
            title: "Sample Transfer",
            sourceURL: url,
            quality: .unknown,
            state: .completed,
            progress: 1.0,
            bytesWritten: 2048,
            totalBytes: 2048,
            localFileName: "test.mp4",
            completedAt: Date()
        )

        store.saveTasks([task])

        let reloadedStore = DownloadPersistenceStore(baseDirectoryURL: tempDirectoryURL)
        let loaded = reloadedStore.loadTasks()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.id, task.id)
        XCTAssertEqual(loaded.first?.title, "Sample Transfer")
        XCTAssertEqual(loaded.first?.localFileName, "test.mp4")
        XCTAssertEqual(loaded.first?.state, .completed)
    }
}
