import Foundation
import Combine

/// ViewModel for VORTEX Settings: download preferences, quality, storage overview, and app info.
@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var settings: SettingsService
    @Published private(set) var storageOverview: StorageOverview
    @Published private(set) var hasSampleVideos: Bool = false
    @Published private(set) var totalVideosCount: Int = 0
    @Published private(set) var hasPlaybackHistory: Bool = false
    @Published var errorMessage: String?

    private let storageService: StorageServiceProtocol
    private let mediaLibrary: MediaLibraryServiceProtocol
    private let progressStore: PlaybackProgressStoreProtocol?
    private var cancellables = Set<AnyCancellable>()

    init(
        settings: SettingsService,
        storageService: StorageServiceProtocol,
        mediaLibrary: MediaLibraryServiceProtocol,
        progressStore: PlaybackProgressStoreProtocol? = nil
    ) {
        self.settings = settings
        self.storageService = storageService
        self.mediaLibrary = mediaLibrary
        self.progressStore = progressStore
        self.storageOverview = storageService.currentOverview()

        settings.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        mediaLibrary.videosPublisher
            .sink { [weak self] videos in
                self?.hasSampleVideos = videos.contains(where: \.isSample)
                self?.totalVideosCount = videos.count
                self?.refreshStorage()
            }
            .store(in: &cancellables)

        progressStore?.recordsPublisher
            .map { !$0.isEmpty }
            .assign(to: &$hasPlaybackHistory)
    }

    func refreshStorage() {
        storageOverview = storageService.currentOverview()
    }

    func removeSampleVideos() {
        mediaLibrary.removeSampleVideos()
        refreshStorage()
    }

    func clearPlaybackHistory() {
        progressStore?.clearAll()
    }

    func clearAllOfflineMedia() {
        do {
            try mediaLibrary.clearAllVideos()
            progressStore?.clearAll()
            refreshStorage()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var appVersionDisplay: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
