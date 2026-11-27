import XCTest
import Combine
@testable import VORTEX

@MainActor
final class LibraryViewModelTests: XCTestCase {
    private final class MockMediaLibraryService: ObservableObject, MediaLibraryServiceProtocol {
        @Published var videos: [VideoItem] = []
        var videosPublisher: Published<[VideoItem]>.Publisher { $videos }

        var availableFileIDs: Set<UUID> = []

        func loadLibrary() {}
        func localFileURL(for item: VideoItem) -> URL? {
            availableFileIDs.contains(item.id)
                ? URL(fileURLWithPath: "/tmp/\(item.localFileName)")
                : nil
        }
        func thumbnailURL(for item: VideoItem) -> URL? { nil }
        func importDownloadedFile(from temporaryURL: URL, title: String, sourceURL: URL, quality: VideoQuality) async throws -> VideoItem {
            fatalError("Not used in LibraryViewModelTests")
        }
        func deleteVideo(id: UUID) throws { videos.removeAll { $0.id == id } }
        func removeSampleVideos() { videos.removeAll { $0.isSample } }
        func clearAllVideos() throws { videos.removeAll() }
    }

    func testSearchAndSortOrdersAndFileAvailability() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/video.mp4"))
        let now = Date()
        let v1 = VideoItem(title: "Zebra", sourceURL: url, localFileName: "z.mp4", durationSeconds: 10, fileSizeBytes: 500, quality: .hd720p, createdAt: now.addingTimeInterval(-100))
        let v2 = VideoItem(title: "Alpha", sourceURL: url, localFileName: "a.mp4", durationSeconds: 20, fileSizeBytes: 100, quality: .fullHD1080p, createdAt: now)
        let v3 = VideoItem(title: "Middle", sourceURL: url, localFileName: "m.mp4", durationSeconds: 30, fileSizeBytes: 900, quality: .uhd4k, createdAt: now.addingTimeInterval(-50))

        let library = MockMediaLibraryService()
        library.videos = [v1, v2, v3]
        library.availableFileIDs = [v2.id]

        let viewModel = LibraryViewModel(mediaLibrary: library)

        XCTAssertEqual(viewModel.filteredVideos.map(\.title), ["Alpha", "Middle", "Zebra"]) // Newest first

        viewModel.sortOrder = .title
        XCTAssertEqual(viewModel.filteredVideos.map(\.title), ["Alpha", "Middle", "Zebra"])

        viewModel.sortOrder = .size
        XCTAssertEqual(viewModel.filteredVideos.map(\.title), ["Middle", "Zebra", "Alpha"])

        viewModel.searchQuery = "zeb"
        XCTAssertEqual(viewModel.filteredVideos.map(\.title), ["Zebra"])

        XCTAssertTrue(viewModel.isFileAvailable(for: v2))
        XCTAssertFalse(viewModel.isFileAvailable(for: v1))
    }

    func testAudioOnlyItemsAreExcludedFromVideoLibraryAndCountedSeparately() throws {
        let videoURL = try XCTUnwrap(URL(string: "https://example.com/clip.mp4"))
        let audioURL = try XCTUnwrap(URL(string: "https://example.com/podcast.m4a"))

        let videoItem = VideoItem(title: "Video", sourceURL: videoURL, localFileName: "clip.mp4", durationSeconds: 30, fileSizeBytes: 500, quality: .unknown)
        let audioItem = VideoItem(title: "Audio", sourceURL: audioURL, localFileName: "podcast.m4a", durationSeconds: 60, fileSizeBytes: 200, quality: .audioOnly)

        let library = MockMediaLibraryService()
        library.videos = [videoItem, audioItem]

        let viewModel = LibraryViewModel(mediaLibrary: library)
        XCTAssertEqual(viewModel.videoCount, 1)
        XCTAssertEqual(viewModel.audioOnlyCount, 1)
        XCTAssertEqual(viewModel.filteredVideos.map(\.id), [videoItem.id])
    }
}
