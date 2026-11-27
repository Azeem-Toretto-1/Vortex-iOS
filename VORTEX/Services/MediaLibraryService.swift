import Foundation
import AVFoundation
import Combine

/// Contract for managing persisted offline video metadata and local media files.
@MainActor
protocol MediaLibraryServiceProtocol: AnyObject {
    var videosPublisher: Published<[VideoItem]>.Publisher { get }
    var videos: [VideoItem] { get }

    func loadLibrary()
    func localFileURL(for item: VideoItem) -> URL?
    func thumbnailURL(for item: VideoItem) -> URL?
    func importDownloadedFile(
        from temporaryURL: URL,
        title: String,
        sourceURL: URL,
        quality: VideoQuality
    ) async throws -> VideoItem
    func deleteVideo(id: UUID) throws
    func removeSampleVideos()
    func clearAllVideos() throws
}

/// FileManager-backed local media library compatible with iOS 16.0+.
@MainActor
final class LocalMediaLibraryService: ObservableObject, MediaLibraryServiceProtocol {
    @Published private(set) var videos: [VideoItem] = []
    var videosPublisher: Published<[VideoItem]>.Publisher { $videos }

    private let fileManager: FileManager
    private let thumbnailService: ThumbnailServiceProtocol
    private let mediaDirectoryURL: URL
    private let seedSamplesIfEmpty: Bool
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private var indexFileURL: URL {
        mediaDirectoryURL.appendingPathComponent("library_index.json")
    }

    private var videosDirectoryURL: URL {
        mediaDirectoryURL.appendingPathComponent("Videos", isDirectory: true)
    }

    init(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil,
        thumbnailService: ThumbnailServiceProtocol? = nil,
        seedSamplesIfEmpty: Bool = true
    ) {
        self.fileManager = fileManager
        let resolvedBase = baseDirectoryURL ?? fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VortexMedia", isDirectory: true)
        self.mediaDirectoryURL = resolvedBase
        self.thumbnailService = thumbnailService ?? AVThumbnailService(
            fileManager: fileManager,
            baseMediaDirectory: resolvedBase
        )
        self.seedSamplesIfEmpty = seedSamplesIfEmpty

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        ensureMediaDirectoryExists()
        loadLibrary()
    }

    func loadLibrary() {
        ensureMediaDirectoryExists()

        guard fileManager.fileExists(atPath: indexFileURL.path),
              let data = try? Data(contentsOf: indexFileURL),
              let decoded = try? decoder.decode([VideoItem].self, from: data) else {
            videos = seedSamplesIfEmpty ? VideoItem.sampleItems : []
            if seedSamplesIfEmpty {
                persistIndex()
            }
            return
        }

        videos = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    func localFileURL(for item: VideoItem) -> URL? {
        let primaryCandidate = videosDirectoryURL.appendingPathComponent(item.localFileName)
        if fileManager.fileExists(atPath: primaryCandidate.path) {
            return primaryCandidate
        }
        let legacyCandidate = mediaDirectoryURL.appendingPathComponent(item.localFileName)
        return fileManager.fileExists(atPath: legacyCandidate.path) ? legacyCandidate : nil
    }

    func thumbnailURL(for item: VideoItem) -> URL? {
        thumbnailService.thumbnailURL(for: item.thumbnailFileName)
    }

    func importDownloadedFile(
        from temporaryURL: URL,
        title: String,
        sourceURL: URL,
        quality: VideoQuality
    ) async throws -> VideoItem {
        ensureMediaDirectoryExists()

        let ext = temporaryURL.pathExtension.isEmpty ? "mp4" : temporaryURL.pathExtension.lowercased()
        var itemID = UUID()
        var fileName = "\(itemID.uuidString).\(ext)"
        var destinationURL = videosDirectoryURL.appendingPathComponent(fileName)

        while fileManager.fileExists(atPath: destinationURL.path) {
            itemID = UUID()
            fileName = "\(itemID.uuidString).\(ext)"
            destinationURL = videosDirectoryURL.appendingPathComponent(fileName)
        }

        try fileManager.moveItem(at: temporaryURL, to: destinationURL)

        let attributes = try fileManager.attributesOfItem(atPath: destinationURL.path)
        let fileSize = (attributes[.size] as? NSNumber)?.int64Value ?? 0

        let asset = AVURLAsset(url: destinationURL)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        let validDuration = duration.isFinite ? duration : 0

        let mediaKind: MediaKind = (quality == .audioOnly || ext == "m4a") ? .audio : .video
        let thumbnailName = mediaKind == .audio
            ? nil
            : await thumbnailService.generateThumbnail(for: destinationURL, id: itemID)

        let item = VideoItem(
            id: itemID,
            title: title,
            sourceURL: sourceURL,
            localFileName: fileName,
            thumbnailFileName: thumbnailName,
            durationSeconds: validDuration,
            fileSizeBytes: fileSize,
            quality: quality,
            mediaKind: mediaKind,
            createdAt: Date(),
            isSample: false
        )

        videos.insert(item, at: 0)
        persistIndex()
        return item
    }

    func deleteVideo(id: UUID) throws {
        guard let index = videos.firstIndex(where: { $0.id == id }) else { return }
        let item = videos[index]

        if let fileURL = localFileURL(for: item) {
            try fileManager.removeItem(at: fileURL)
        }

        thumbnailService.deleteThumbnail(fileName: item.thumbnailFileName)

        videos.remove(at: index)
        persistIndex()
    }

    func removeSampleVideos() {
        videos.removeAll { $0.isSample }
        persistIndex()
    }

    func clearAllVideos() throws {
        for item in videos {
            if let fileURL = localFileURL(for: item) {
                try fileManager.removeItem(at: fileURL)
            }
            thumbnailService.deleteThumbnail(fileName: item.thumbnailFileName)
        }
        videos.removeAll()
        persistIndex()
    }

    private func ensureMediaDirectoryExists() {
        if !fileManager.fileExists(atPath: mediaDirectoryURL.path) {
            try? fileManager.createDirectory(at: mediaDirectoryURL, withIntermediateDirectories: true)
        }
        if !fileManager.fileExists(atPath: videosDirectoryURL.path) {
            try? fileManager.createDirectory(at: videosDirectoryURL, withIntermediateDirectories: true)
        }
    }

    private func persistIndex() {
        guard let data = try? encoder.encode(videos) else { return }
        try? data.write(to: indexFileURL, options: .atomic)
    }
}
