import XCTest
import Combine
@testable import VORTEX

final class VortexAppGroupTests: XCTestCase {
    private var tempDirectoryURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VORTEXAppGroup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        try super.tearDownWithError()
    }

    func testQueuePreservesMultiplePendingRequestsWithoutOverwriting() throws {
        let url1 = try XCTUnwrap(URL(string: "https://example.com/first.mp4"))
        let url2 = try XCTUnwrap(URL(string: "https://example.com/second.mp4"))

        XCTAssertTrue(VortexAppGroup.enqueuePendingURL(url1, baseDirectoryURL: tempDirectoryURL))
        XCTAssertTrue(VortexAppGroup.enqueuePendingURL(url2, baseDirectoryURL: tempDirectoryURL))
        // Duplicate URL is ignored while still pending
        XCTAssertFalse(VortexAppGroup.enqueuePendingURL(url1, baseDirectoryURL: tempDirectoryURL))

        let all = VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(all.map(\.urlString), [url1.absoluteString, url2.absoluteString])
    }

    func testTwoPhaseConsumptionOnlyRemovesMarkedRequest() throws {
        let url1 = try XCTUnwrap(URL(string: "https://example.com/one.mp4"))
        let url2 = try XCTUnwrap(URL(string: "https://example.com/two.mp4"))

        VortexAppGroup.enqueuePendingURL(url1, baseDirectoryURL: tempDirectoryURL)
        VortexAppGroup.enqueuePendingURL(url2, baseDirectoryURL: tempDirectoryURL)

        let peekedFirst = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
        XCTAssertEqual(peekedFirst.urlString, url1.absoluteString)
        // Peeking again returns the same item until marked consumed
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, peekedFirst.id)

        VortexAppGroup.markRequestConsumed(id: peekedFirst.id, baseDirectoryURL: tempDirectoryURL)
        let peekedSecond = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
        XCTAssertEqual(peekedSecond.urlString, url2.absoluteString)
    }

    func testConcurrentEnqueuePreservesAllUniqueURLs() throws {
        let urls = try (0..<12).map { index in
            try XCTUnwrap(URL(string: "https://example.com/video-\(index).mp4"))
        }

        DispatchQueue.concurrentPerform(iterations: urls.count) { index in
            VortexAppGroup.enqueuePendingURL(urls[index], baseDirectoryURL: tempDirectoryURL)
        }

        let stored = VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(Set(stored.map(\.urlString)), Set(urls.map(\.absoluteString)))
    }

    @MainActor
    func testHomeViewModelProcessesPendingShareRequestExactlyOnce() async throws {
        final class CountingAnalyzer: VideoSourceAnalyzerProtocol {
            var analyzeCallCount = 0
            func analyze(urlString: String) async throws -> VideoAnalysisResult {
                analyzeCallCount += 1
                let url = try XCTUnwrap(URL(string: urlString))
                return VideoAnalysisResult(
                    sourceURL: url,
                    suggestedTitle: "Shared Clip",
                    hostDisplayName: url.host ?? "example.com",
                    availableQualities: [.unknown],
                    isDirectMediaFile: true,
                    authorizationNote: "Direct"
                )
            }
        }

        final class StubDownloads: ObservableObject, DownloadServiceProtocol {
            @Published var tasks: [DownloadTaskItem] = []
            var tasksPublisher: Published<[DownloadTaskItem]>.Publisher { $tasks }
            func enqueueDownload(from analysis: VideoAnalysisResult, quality: VideoQuality) {}
            func pauseDownload(id: UUID) {}
            func resumeDownload(id: UUID) {}
            func retryDownload(id: UUID) {}
            func cancelDownload(id: UUID) {}
            func clearCompleted() {}
        }

        final class StubLibrary: ObservableObject, MediaLibraryServiceProtocol {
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

        let sharedURL = try XCTUnwrap(URL(string: "https://example.com/shared.mp4"))
        VortexAppGroup.enqueuePendingURL(sharedURL, baseDirectoryURL: tempDirectoryURL)
        let request = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let analyzer = CountingAnalyzer()
        let viewModel = HomeViewModel(
            analyzer: analyzer,
            downloadService: StubDownloads(),
            mediaLibrary: StubLibrary(),
            settings: SettingsService()
        )

        await viewModel.handlePendingShareRequest(request, baseDirectoryURL: tempDirectoryURL)
        await viewModel.handlePendingShareRequest(request, baseDirectoryURL: tempDirectoryURL)

        XCTAssertEqual(analyzer.analyzeCallCount, 1)
        XCTAssertNil(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
    }

    func testCorruptedQueueFileRecoversGracefully() throws {
        let queueFile = tempDirectoryURL.appendingPathComponent("shared_pending_urls.json")
        try Data("corrupted-json".utf8).write(to: queueFile)

        XCTAssertTrue(VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL).isEmpty)
        XCTAssertNil(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
    }
}
