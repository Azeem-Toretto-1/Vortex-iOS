import Foundation
import Combine

enum LibrarySortOrder: String, CaseIterable, Identifiable {
    case newest = "Newest"
    case title = "Title"
    case size = "Largest"

    var id: String { rawValue }
}

/// Manages the offline video library, search filtering, sorting, and deletion.
@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var searchQuery: String = ""
    @Published var sortOrder: LibrarySortOrder = .newest
    @Published private(set) var videos: [VideoItem] = []
    @Published private(set) var playbackRecords: [UUID: PlaybackProgressRecord] = [:]
    @Published var errorMessage: String?

    private let mediaLibrary: MediaLibraryServiceProtocol
    private let progressStore: PlaybackProgressStoreProtocol?
    private var cancellables = Set<AnyCancellable>()

    init(
        mediaLibrary: MediaLibraryServiceProtocol,
        progressStore: PlaybackProgressStoreProtocol? = nil
    ) {
        self.mediaLibrary = mediaLibrary
        self.progressStore = progressStore

        mediaLibrary.videosPublisher
            .assign(to: &$videos)

        progressStore?.recordsPublisher
            .assign(to: &$playbackRecords)
    }

    var videoCount: Int {
        videos.filter { !$0.isAudioOnly }.count
    }

    var audioOnlyCount: Int {
        videos.filter(\.isAudioOnly).count
    }

    var filteredVideos: [VideoItem] {
        let videoItems = videos.filter { !$0.isAudioOnly }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = query.isEmpty
            ? videoItems
            : videoItems.filter { $0.title.localizedCaseInsensitiveContains(query) }

        switch sortOrder {
        case .newest:
            return matching.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return matching.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .size:
            return matching.sorted { $0.fileSizeBytes > $1.fileSizeBytes }
        }
    }

    func deleteVideo(_ video: VideoItem) {
        do {
            try mediaLibrary.deleteVideo(id: video.id)
            progressStore?.removeProgress(for: video.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func playbackProgress(for video: VideoItem) -> PlaybackProgressRecord? {
        playbackRecords[video.id]
    }

    func thumbnailURL(for video: VideoItem) -> URL? {
        mediaLibrary.thumbnailURL(for: video)
    }

    func isFileAvailable(for video: VideoItem) -> Bool {
        mediaLibrary.localFileURL(for: video) != nil
    }
}
