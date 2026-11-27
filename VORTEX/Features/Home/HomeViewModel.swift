import Foundation
import UIKit
import Combine

/// Coordinates URL input, clipboard pasting, authorized source analysis, and recent videos on Home.
@MainActor
final class HomeViewModel: ObservableObject {
    @Published var urlInput: String = ""
    @Published private(set) var isAnalyzing: Bool = false
    @Published private(set) var analysisResult: VideoAnalysisResult?
    @Published var selectedQuality: VideoQuality
    @Published private(set) var errorMessage: String?
    @Published private(set) var recentVideos: [VideoItem] = []
    @Published private(set) var activeDownloadsCount: Int = 0

    private let analyzer: VideoSourceAnalyzerProtocol
    private let downloadService: DownloadServiceProtocol
    private let mediaLibrary: MediaLibraryServiceProtocol
    private let settings: SettingsService
    private var cancellables = Set<AnyCancellable>()
    private var handledShareRequestIDs = Set<UUID>()

    init(
        analyzer: VideoSourceAnalyzerProtocol,
        downloadService: DownloadServiceProtocol,
        mediaLibrary: MediaLibraryServiceProtocol,
        settings: SettingsService
    ) {
        self.analyzer = analyzer
        self.downloadService = downloadService
        self.mediaLibrary = mediaLibrary
        self.settings = settings
        self.selectedQuality = settings.defaultQuality

        mediaLibrary.videosPublisher
            .map { Array($0.filter { !$0.isAudioOnly }.prefix(4)) }
            .assign(to: &$recentVideos)

        downloadService.tasksPublisher
            .map { $0.filter(\.isActive).count }
            .assign(to: &$activeDownloadsCount)
    }

    func pasteFromClipboard() {
        if let clipboardString = UIPasteboard.general.string {
            urlInput = clipboardString.trimmingCharacters(in: .whitespacesAndNewlines)
            errorMessage = nil
        }
    }

    func clearInput() {
        urlInput = ""
        analysisResult = nil
        errorMessage = nil
    }

    func analyzeURL() async {
        errorMessage = nil
        analysisResult = nil
        isAnalyzing = true
        defer { isAnalyzing = false }

        do {
            let result = try await analyzer.analyze(urlString: urlInput)
            analysisResult = result
            if result.availableQualities.contains(settings.defaultQuality) {
                selectedQuality = settings.defaultQuality
            } else if let first = result.availableQualities.first {
                selectedQuality = first
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func startDownload() -> Bool {
        guard let analysisResult, analysisResult.isDownloadEligible else { return false }
        let targetURL = analysisResult.downloadURL(for: selectedQuality)
        let isDuplicate = downloadService.tasks.contains {
            $0.isActive && $0.sourceURL == targetURL && $0.quality == selectedQuality
        }
        if isDuplicate {
            errorMessage = VortexError.duplicateDownload.localizedDescription
            return false
        }

        downloadService.enqueueDownload(from: analysisResult, quality: selectedQuality)
        self.analysisResult = nil
        self.urlInput = ""
        self.errorMessage = nil
        return true
    }

    func thumbnailURL(for video: VideoItem) -> URL? {
        mediaLibrary.thumbnailURL(for: video)
    }

    func handleIncomingSharedURL(_ url: URL) async {
        urlInput = url.absoluteString
        errorMessage = nil
        await analyzeURL()
    }

    func handlePendingShareRequest(
        _ request: VortexAppGroup.PendingShareRequest,
        baseDirectoryURL: URL? = nil
    ) async {
        guard handledShareRequestIDs.insert(request.id).inserted else { return }
        guard let url = SharedURLExtractor.validatedHTTPURL(from: request.urlString) else {
            VortexAppGroup.markRequestConsumed(id: request.id, baseDirectoryURL: baseDirectoryURL)
            return
        }

        VortexAppGroup.markRequestConsumed(id: request.id, baseDirectoryURL: baseDirectoryURL)
        await handleIncomingSharedURL(url)
    }
}
