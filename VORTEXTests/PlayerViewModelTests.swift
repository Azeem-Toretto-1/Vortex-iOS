import XCTest
import Combine
@testable import VORTEX

@MainActor
final class PlayerViewModelTests: XCTestCase {
    private final class EmptyMediaLibrary: ObservableObject, MediaLibraryServiceProtocol {
        @Published var videos: [VideoItem] = []
        var videosPublisher: Published<[VideoItem]>.Publisher { $videos }

        func loadLibrary() {}
        func localFileURL(for item: VideoItem) -> URL? { nil }
        func thumbnailURL(for item: VideoItem) -> URL? { nil }
        func importDownloadedFile(from temporaryURL: URL, title: String, sourceURL: URL, quality: VideoQuality) async throws -> VideoItem {
            fatalError("Not used")
        }
        func deleteVideo(id: UUID) throws {}
        func removeSampleVideos() {}
        func clearAllVideos() throws {}
    }

    func testPlaybackSpeedsMatchSpecification() {
        XCTAssertEqual(PlaybackSpeed.allCases.map(\.rawValue), [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
        XCTAssertEqual(PlaybackSpeed.allCases.map(\.label), ["0.5x", "0.75x", "1x", "1.25x", "1.5x", "2x"])
    }

    func testClampedSeekTimeHandlesBoundsAndInvalidValues() {
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: -10, duration: 100), 0)
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: 150, duration: 100), 100)
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: 42, duration: 100), 42)
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: .nan, duration: 100), 0)
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: .infinity, duration: 100), 0)
    }

    func testMissingLocalFileSetsMissingMediaError() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/missing.mp4"))
        let item = VideoItem(
            title: "Missing Video",
            sourceURL: url,
            localFileName: "missing.mp4",
            durationSeconds: 60,
            fileSizeBytes: 1024,
            quality: .unknown,
            isSample: false
        )

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let progressStore = LocalPlaybackProgressStore(baseDirectoryURL: tempDir)
        let viewModel = PlayerViewModel(
            video: item,
            mediaLibrary: EmptyMediaLibrary(),
            progressStore: progressStore
        )

        XCTAssertNil(viewModel.player)
        XCTAssertEqual(viewModel.errorMessage, VortexError.missingMediaFile.localizedDescription)
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testSampleItemSetsSampleUnavailableMessageAndZeroDurationSeekClamps() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/sample.mp4"))
        let sample = VideoItem(
            title: "Sample",
            sourceURL: url,
            localFileName: "sample.mp4",
            durationSeconds: 0,
            fileSizeBytes: 1024,
            quality: .fullHD1080p,
            isSample: true
        )

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let progressStore = LocalPlaybackProgressStore(baseDirectoryURL: tempDir)
        let viewModel = PlayerViewModel(
            video: sample,
            mediaLibrary: EmptyMediaLibrary(),
            progressStore: progressStore
        )

        XCTAssertNil(viewModel.player)
        XCTAssertEqual(
            viewModel.errorMessage,
            "This is a sample library entry. Download an authorized video file to play it offline."
        )
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: -5, duration: 0), 0)
        XCTAssertEqual(PlayerViewModel.clampedSeekTime(target: 25, duration: 0), 25)
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testAudioOnlyItemCannotEnterVideoPlayer() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/audio.m4a"))
        let audioItem = VideoItem(
            title: "Podcast",
            sourceURL: url,
            localFileName: "audio.m4a",
            durationSeconds: 180,
            fileSizeBytes: 2048,
            quality: .audioOnly,
            isSample: false
        )

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let progressStore = LocalPlaybackProgressStore(baseDirectoryURL: tempDir)
        let viewModel = PlayerViewModel(
            video: audioItem,
            mediaLibrary: EmptyMediaLibrary(),
            progressStore: progressStore
        )

        XCTAssertNil(viewModel.player)
        XCTAssertEqual(viewModel.errorMessage, "Audio-only files cannot be opened in the video player.")
        try? FileManager.default.removeItem(at: tempDir)
    }
}
