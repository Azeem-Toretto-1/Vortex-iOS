import XCTest
@testable import VORTEX

@MainActor
final class PlaybackProgressStoreTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXPlaybackProgress-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testSaveAndReloadPlaybackProgressAcrossInstances() {
        let videoID = UUID()
        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)

        store.saveProgress(videoID: videoID, positionSeconds: 45.0, durationSeconds: 120.0, isCompleted: false)
        XCTAssertEqual(store.resumePosition(for: videoID), 45.0)

        let reloaded = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)
        let record = reloaded.progress(for: videoID)
        XCTAssertEqual(record?.positionSeconds, 45.0)
        XCTAssertEqual(record?.durationSeconds, 120.0)
        XCTAssertEqual(record?.isCompleted, false)
        XCTAssertEqual(reloaded.resumePosition(for: videoID), 45.0)
    }

    func testCompletedVideoDoesNotResumeFromEnd() {
        let videoID = UUID()
        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)

        store.saveProgress(videoID: videoID, positionSeconds: 120.0, durationSeconds: 120.0, isCompleted: true)
        XCTAssertTrue(store.progress(for: videoID)?.isCompleted == true)
        XCTAssertNil(store.resumePosition(for: videoID))
    }

    func testSanitizesInvalidPositions() {
        let videoID = UUID()
        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)

        store.saveProgress(videoID: videoID, positionSeconds: -15.0, durationSeconds: 100.0, isCompleted: false)
        XCTAssertEqual(store.progress(for: videoID)?.positionSeconds, 0)
        XCTAssertNil(store.resumePosition(for: videoID))

        store.saveProgress(videoID: videoID, positionSeconds: .nan, durationSeconds: 100.0, isCompleted: false)
        XCTAssertEqual(store.progress(for: videoID)?.positionSeconds, 0)

        store.saveProgress(videoID: videoID, positionSeconds: 250.0, durationSeconds: 100.0, isCompleted: false)
        XCTAssertEqual(store.progress(for: videoID)?.positionSeconds, 100.0)
        XCTAssertTrue(store.progress(for: videoID)?.isCompleted == true)
    }

    func testRemoveProgressDeletesRecord() {
        let videoID = UUID()
        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)

        store.saveProgress(videoID: videoID, positionSeconds: 30.0, durationSeconds: 100.0, isCompleted: false)
        XCTAssertNotNil(store.progress(for: videoID))

        store.removeProgress(for: videoID)
        XCTAssertNil(store.progress(for: videoID))
    }

    func testShortVideoNearEndMarksCompletedAndClearAllRemovesAll() {
        let shortID = UUID()
        let secondID = UUID()
        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)

        store.saveProgress(videoID: shortID, positionSeconds: 7.9, durationSeconds: 8.0, isCompleted: false)
        XCTAssertTrue(store.progress(for: shortID)?.isCompleted == true)
        XCTAssertNil(store.resumePosition(for: shortID))

        store.saveProgress(videoID: secondID, positionSeconds: 0.8, durationSeconds: 60.0, isCompleted: false)
        XCTAssertNil(store.resumePosition(for: secondID))

        store.clearAll()
        XCTAssertTrue(store.records.isEmpty)
    }

    func testCorruptedProgressFileRecoversToEmptyRecords() throws {
        let file = tempDirectoryURL.appendingPathComponent("playback_progress.json")
        try Data("not-valid-json".utf8).write(to: file)

        let store = LocalPlaybackProgressStore(baseDirectoryURL: tempDirectoryURL)
        XCTAssertTrue(store.records.isEmpty)
    }
}
