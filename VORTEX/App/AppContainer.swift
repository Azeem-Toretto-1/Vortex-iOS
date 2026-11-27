import Foundation
import Combine

/// Centralized dependency container wiring VORTEX services and feature view models.
@MainActor
final class AppContainer: ObservableObject {
    let settingsService: SettingsService
    let mediaLibraryService: LocalMediaLibraryService
    let playbackProgressStore: LocalPlaybackProgressStore
    let storageService: LocalStorageService
    let networkMonitorService: NetworkMonitorService
    let sourceAnalyzer: AuthorizedVideoSourceAnalyzer
    let downloadService: URLSessionDownloadService

    let homeViewModel: HomeViewModel
    let downloadsViewModel: DownloadsViewModel
    let libraryViewModel: LibraryViewModel
    let settingsViewModel: SettingsViewModel

    init() {
        let settings = SettingsService()
        let library = LocalMediaLibraryService()
        let progressStore = LocalPlaybackProgressStore()
        let storage = LocalStorageService()
        let networkMonitor = NetworkMonitorService()
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [
            InternetArchiveProvider(),
            VimeoMetadataProvider(),
            DirectMediaSourceProvider()
        ])
        let downloads = URLSessionDownloadService(
            mediaLibrary: library,
            settings: settings,
            storageService: storage
        )

        self.settingsService = settings
        self.mediaLibraryService = library
        self.playbackProgressStore = progressStore
        self.storageService = storage
        self.networkMonitorService = networkMonitor
        self.sourceAnalyzer = analyzer
        self.downloadService = downloads

        self.homeViewModel = HomeViewModel(
            analyzer: analyzer,
            downloadService: downloads,
            mediaLibrary: library,
            settings: settings
        )
        self.downloadsViewModel = DownloadsViewModel(
            downloadService: downloads,
            networkMonitor: networkMonitor,
            settings: settings
        )
        self.libraryViewModel = LibraryViewModel(
            mediaLibrary: library,
            progressStore: progressStore
        )
        self.settingsViewModel = SettingsViewModel(
            settings: settings,
            storageService: storage,
            mediaLibrary: library,
            progressStore: progressStore,
            downloadService: downloads
        )
    }
}
