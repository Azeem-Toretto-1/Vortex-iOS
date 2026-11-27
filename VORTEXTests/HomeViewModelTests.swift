import XCTest
import Combine
@testable import VORTEX

@MainActor
final class HomeViewModelTests: XCTestCase {
    private final class StubAnalyzer: VideoSourceAnalyzerProtocol {
        var result: VideoAnalysisResult?
        func analyze(urlString: String) async throws -> VideoAnalysisResult {
            if let result { return result }
            throw VortexError.invalidURL
        }
    }

    private final class StubDownloadService: ObservableObject, DownloadServiceProtocol {
        @Published var tasks: [DownloadTaskItem] = []
        var tasksPublisher: Published<[DownloadTaskItem]>.Publisher { $tasks }

        private(set) var enqueuedCount = 0

        func enqueueDownload(from analysis: VideoAnalysisResult, quality: VideoQuality) {
            enqueuedCount += 1
            tasks.insert(
                DownloadTaskItem(
                    title: analysis.suggestedTitle,
                    sourceURL: analysis.sourceURL,
                    quality: quality,
                    state: .downloading
                ),
                at: 0
            )
        }
        func pauseDownload(id: UUID) {}
        func resumeDownload(id: UUID) {}
        func retryDownload(id: UUID) {}
        func cancelDownload(id: UUID) {}
        func clearCompleted() {}
        func clearCompletedLocalFileReferences() {}
    }

    private final class StubMediaLibrary: ObservableObject, MediaLibraryServiceProtocol {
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

    func testDuplicateDownloadSetsErrorMessageAndDoesNotEnqueueAgain() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/clip.mp4"))
        let analyzer = StubAnalyzer()
        analyzer.result = VideoAnalysisResult(
            sourceURL: url,
            suggestedTitle: "Clip",
            hostDisplayName: "example.com",
            availableQualities: [.unknown],
            isDirectMediaFile: true,
            authorizationNote: "Direct media"
        )

        let downloads = StubDownloadService()
        let viewModel = HomeViewModel(
            analyzer: analyzer,
            downloadService: downloads,
            mediaLibrary: StubMediaLibrary(),
            settings: SettingsService()
        )

        viewModel.urlInput = url.absoluteString
        await viewModel.analyzeURL()
        XCTAssertTrue(viewModel.startDownload())
        XCTAssertEqual(downloads.enqueuedCount, 1)

        // Re-analyze the exact same URL and attempt to queue again while active
        viewModel.urlInput = url.absoluteString
        await viewModel.analyzeURL()
        XCTAssertFalse(viewModel.startDownload())
        XCTAssertEqual(downloads.enqueuedCount, 1)
        XCTAssertEqual(viewModel.errorMessage, VortexError.duplicateDownload.localizedDescription)
    }
}
