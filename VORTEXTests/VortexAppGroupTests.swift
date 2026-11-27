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
            func clearCompletedLocalFileReferences() {}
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

    @MainActor
    func testTransientErrorPreservesPendingRequestForRelaunchRecoveryWhilePermanentErrorConsumesIt() async throws {
        final class ScriptedAnalyzer: VideoSourceAnalyzerProtocol {
            var nextError: Error?
            var callCount = 0
            func analyze(urlString: String) async throws -> VideoAnalysisResult {
                callCount += 1
                if let nextError { throw nextError }
                let url = try XCTUnwrap(URL(string: urlString))
                return VideoAnalysisResult(
                    sourceURL: url,
                    suggestedTitle: "Recovered",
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
            func clearCompletedLocalFileReferences() {}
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

        let url1 = try XCTUnwrap(URL(string: "https://example.com/transient.mp4"))
        let url2 = try XCTUnwrap(URL(string: "https://example.com/unsupported"))
        VortexAppGroup.enqueuePendingURL(url1, baseDirectoryURL: tempDirectoryURL)
        VortexAppGroup.enqueuePendingURL(url2, baseDirectoryURL: tempDirectoryURL)

        let req1 = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
        let analyzer = ScriptedAnalyzer()
        analyzer.nextError = VortexError.networkTimeout

        let firstSessionVM = HomeViewModel(
            analyzer: analyzer,
            downloadService: StubDownloads(),
            mediaLibrary: StubLibrary(),
            settings: SettingsService()
        )

        await firstSessionVM.handlePendingShareRequest(req1, baseDirectoryURL: tempDirectoryURL)
        // Transient error must keep req1 persisted in the queue, and prevent duplicate run in same session
        await firstSessionVM.handlePendingShareRequest(req1, baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(analyzer.callCount, 1)
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, req1.id)

        // Simulate app termination + reopen: fresh HomeViewModel recovers req1 and succeeds
        analyzer.nextError = nil
        let reopenedVM = HomeViewModel(
            analyzer: analyzer,
            downloadService: StubDownloads(),
            mediaLibrary: StubLibrary(),
            settings: SettingsService()
        )
        await reopenedVM.handlePendingShareRequest(req1, baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.urlString, url2.absoluteString)

        // Permanent unsupportedSource error must consume req2 so it does not block the queue
        let req2 = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
        analyzer.nextError = VortexError.unsupportedSource("Not supported")
        await reopenedVM.handlePendingShareRequest(req2, baseDirectoryURL: tempDirectoryURL)
        XCTAssertNil(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
    }

    @MainActor
    func testTransientHTTP429And503AndNetworkLossPreserveRequestAndInFlightGuardSkipsWithoutConsuming() async throws {
        final class ControlledAnalyzer: VideoSourceAnalyzerProtocol {
            var nextError: Error?
            var delayNanoseconds: UInt64 = 0
            func analyze(urlString: String) async throws -> VideoAnalysisResult {
                if delayNanoseconds > 0 {
                    try await Task.sleep(nanoseconds: delayNanoseconds)
                }
                if let nextError { throw nextError }
                let url = try XCTUnwrap(URL(string: urlString))
                return VideoAnalysisResult(
                    sourceURL: url,
                    suggestedTitle: "OK",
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
            func clearCompletedLocalFileReferences() {}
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

        // 1. HTTP 429 preserves pending request
        let url429 = try XCTUnwrap(URL(string: "https://example.com/rate-limited.mp4"))
        VortexAppGroup.enqueuePendingURL(url429, baseDirectoryURL: tempDirectoryURL)
        let req429 = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let analyzer429 = ControlledAnalyzer()
        analyzer429.nextError = VortexError.httpError(statusCode: 429)
        let vm1 = HomeViewModel(analyzer: analyzer429, downloadService: StubDownloads(), mediaLibrary: StubLibrary(), settings: SettingsService())
        await vm1.handlePendingShareRequest(req429, baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, req429.id)
        VortexAppGroup.markRequestConsumed(id: req429.id, baseDirectoryURL: tempDirectoryURL)

        // 2. HTTP 503 preserves pending request
        let url503 = try XCTUnwrap(URL(string: "https://example.com/unavailable.mp4"))
        VortexAppGroup.enqueuePendingURL(url503, baseDirectoryURL: tempDirectoryURL)
        let req503 = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let analyzer503 = ControlledAnalyzer()
        analyzer503.nextError = VortexError.httpError(statusCode: 503)
        let vm2 = HomeViewModel(analyzer: analyzer503, downloadService: StubDownloads(), mediaLibrary: StubLibrary(), settings: SettingsService())
        await vm2.handlePendingShareRequest(req503, baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, req503.id)
        VortexAppGroup.markRequestConsumed(id: req503.id, baseDirectoryURL: tempDirectoryURL)

        // 3. Network connection loss (URLError.networkConnectionLost) preserves pending request
        let urlLost = try XCTUnwrap(URL(string: "https://example.com/lost.mp4"))
        VortexAppGroup.enqueuePendingURL(urlLost, baseDirectoryURL: tempDirectoryURL)
        let reqLost = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let analyzerLost = ControlledAnalyzer()
        analyzerLost.nextError = URLError(.networkConnectionLost)
        let vm3 = HomeViewModel(analyzer: analyzerLost, downloadService: StubDownloads(), mediaLibrary: StubLibrary(), settings: SettingsService())
        await vm3.handlePendingShareRequest(reqLost, baseDirectoryURL: tempDirectoryURL)
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, reqLost.id)
        VortexAppGroup.markRequestConsumed(id: reqLost.id, baseDirectoryURL: tempDirectoryURL)

        // 4. In-flight analysis guard skips without consuming and allows later processing
        let urlQueued = try XCTUnwrap(URL(string: "https://example.com/queued.mp4"))
        VortexAppGroup.enqueuePendingURL(urlQueued, baseDirectoryURL: tempDirectoryURL)
        let reqQueued = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let busyAnalyzer = ControlledAnalyzer()
        busyAnalyzer.delayNanoseconds = 80_000_000
        let vm4 = HomeViewModel(analyzer: busyAnalyzer, downloadService: StubDownloads(), mediaLibrary: StubLibrary(), settings: SettingsService())
        vm4.urlInput = "https://example.com/manual.mp4"

        let activeTask = Task { await vm4.analyzeURL() }
        await Task.yield()
        await vm4.handlePendingShareRequest(reqQueued, baseDirectoryURL: tempDirectoryURL)
        // Must still be unconsumed while manual analysis is active
        XCTAssertEqual(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL)?.id, reqQueued.id)

        await activeTask.value
        busyAnalyzer.delayNanoseconds = 0
        await vm4.handlePendingShareRequest(reqQueued, baseDirectoryURL: tempDirectoryURL)
        XCTAssertNil(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))
    }

    @MainActor
    func testClearingPendingLinksWhileRequestIsInFlightDoesNotCorruptOrPreventCompletion() async throws {
        final class DelayedAnalyzer: VideoSourceAnalyzerProtocol {
            func analyze(urlString: String) async throws -> VideoAnalysisResult {
                try await Task.sleep(nanoseconds: 60_000_000)
                let url = try XCTUnwrap(URL(string: urlString))
                return VideoAnalysisResult(
                    sourceURL: url,
                    suggestedTitle: "In-Flight Clip",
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
            func clearCompletedLocalFileReferences() {}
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

        let inFlightURL = try XCTUnwrap(URL(string: "https://example.com/inflight.mp4"))
        let queuedURL = try XCTUnwrap(URL(string: "https://example.com/queued2.mp4"))
        VortexAppGroup.enqueuePendingURL(inFlightURL, baseDirectoryURL: tempDirectoryURL)
        VortexAppGroup.enqueuePendingURL(queuedURL, baseDirectoryURL: tempDirectoryURL)
        let req1 = try XCTUnwrap(VortexAppGroup.peekNextPendingRequest(baseDirectoryURL: tempDirectoryURL))

        let vm = HomeViewModel(
            analyzer: DelayedAnalyzer(),
            downloadService: StubDownloads(),
            mediaLibrary: StubLibrary(),
            settings: SettingsService()
        )

        let task = Task {
            await vm.handlePendingShareRequest(req1, baseDirectoryURL: tempDirectoryURL)
        }
        await Task.yield()

        // Clear all pending links while req1 is actively analyzing
        VortexAppGroup.clearAllPendingRequests(baseDirectoryURL: tempDirectoryURL)
        XCTAssertTrue(VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL).isEmpty)

        await task.value
        // In-flight request still completed analysis cleanly without crashing or corrupting queue
        XCTAssertEqual(vm.analysisResult?.suggestedTitle, "In-Flight Clip")
        XCTAssertTrue(VortexAppGroup.allPendingRequests(baseDirectoryURL: tempDirectoryURL).isEmpty)
    }
}
