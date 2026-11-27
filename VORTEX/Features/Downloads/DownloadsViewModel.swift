import Foundation
import Combine

/// Manages active, paused, and completed download items for the Downloads tab.
@MainActor
final class DownloadsViewModel: ObservableObject {
    @Published private(set) var activeDownloads: [DownloadTaskItem] = []
    @Published private(set) var completedDownloads: [DownloadTaskItem] = []
    @Published private(set) var networkNotice: String?

    private let downloadService: DownloadServiceProtocol
    private var cancellables = Set<AnyCancellable>()

    init(
        downloadService: DownloadServiceProtocol,
        networkMonitor: NetworkMonitorService,
        settings: SettingsService
    ) {
        self.downloadService = downloadService

        downloadService.tasksPublisher
            .sink { [weak self] tasks in
                self?.activeDownloads = tasks.filter(\.isActive)
                self?.completedDownloads = tasks.filter { !$0.isActive }
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3(
            networkMonitor.$isConnected,
            networkMonitor.$isExpensive,
            settings.$wifiOnlyDownloads
        )
        .map { isConnected, isExpensive, wifiOnly in
            if !isConnected {
                return "You are offline. Transfers will resume automatically when connected."
            }
            if isExpensive && wifiOnly {
                return "Wi-Fi Only mode is enabled. Transfers will wait for a Wi-Fi connection."
            }
            return nil
        }
        .assign(to: &$networkNotice)
    }

    func pause(id: UUID) {
        downloadService.pauseDownload(id: id)
    }

    func resume(id: UUID) {
        downloadService.resumeDownload(id: id)
    }

    func retry(id: UUID) {
        downloadService.retryDownload(id: id)
    }

    func cancel(id: UUID) {
        downloadService.cancelDownload(id: id)
    }

    func clearCompleted() {
        downloadService.clearCompleted()
    }
}
