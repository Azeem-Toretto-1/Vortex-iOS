import XCTest
import Combine
@testable import VORTEX

@MainActor
final class DownloadsViewModelTests: XCTestCase {
    private final class MockDownloadService: ObservableObject, DownloadServiceProtocol {
        @Published var tasks: [DownloadTaskItem] = []
        var tasksPublisher: Published<[DownloadTaskItem]>.Publisher { $tasks }

        private(set) var pausedIDs: [UUID] = []
        private(set) var resumedIDs: [UUID] = []
        private(set) var retriedIDs: [UUID] = []
        private(set) var cancelledIDs: [UUID] = []
        private(set) var didClearCompleted = false

        func enqueueDownload(from analysis: VideoAnalysisResult, quality: VideoQuality) {}
        func pauseDownload(id: UUID) { pausedIDs.append(id) }
        func resumeDownload(id: UUID) { resumedIDs.append(id) }
        func retryDownload(id: UUID) { retriedIDs.append(id) }
        func cancelDownload(id: UUID) { cancelledIDs.append(id) }
        func clearCompleted() { didClearCompleted = true }
        func clearCompletedLocalFileReferences() {}
    }

    func testSeparatesActiveAndCompletedDownloadsAndForwardsActions() {
        let mockService = MockDownloadService()
        let activeID = UUID()
        let failedID = UUID()

        mockService.tasks = [
            DownloadTaskItem(
                id: activeID,
                title: "Active Clip",
                sourceURL: URL(string: "https://example.com/active.mp4")!,
                quality: .unknown,
                state: .downloading
            ),
            DownloadTaskItem(
                id: failedID,
                title: "Failed Clip",
                sourceURL: URL(string: "https://example.com/failed.mp4")!,
                quality: .unknown,
                state: .failed,
                errorMessage: "Timed out"
            )
        ]

        let viewModel = DownloadsViewModel(
            downloadService: mockService,
            networkMonitor: NetworkMonitorService(),
            settings: SettingsService()
        )

        XCTAssertEqual(viewModel.activeDownloads.map(\.id), [activeID])
        XCTAssertEqual(viewModel.completedDownloads.map(\.id), [failedID])

        viewModel.pause(id: activeID)
        viewModel.resume(id: activeID)
        viewModel.retry(id: failedID)
        viewModel.cancel(id: activeID)
        viewModel.clearCompleted()

        XCTAssertEqual(mockService.pausedIDs, [activeID])
        XCTAssertEqual(mockService.resumedIDs, [activeID])
        XCTAssertEqual(mockService.retriedIDs, [failedID])
        XCTAssertEqual(mockService.cancelledIDs, [activeID])
        XCTAssertTrue(mockService.didClearCompleted)
    }
}
