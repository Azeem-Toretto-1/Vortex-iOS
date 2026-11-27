import Foundation

/// Distinguishes playable offline video assets from audio-only media files.
enum MediaKind: String, Codable, Hashable {
    case video
    case audio
}

/// Represents an offline media item stored in the user's VORTEX library.
struct VideoItem: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var sourceURL: URL
    var localFileName: String
    var thumbnailFileName: String?
    var durationSeconds: TimeInterval
    var fileSizeBytes: Int64
    var quality: VideoQuality
    var mediaKind: MediaKind
    var createdAt: Date
    var isSample: Bool

    var isAudioOnly: Bool {
        mediaKind == .audio || quality == .audioOnly || localFileName.lowercased().hasSuffix(".m4a")
    }

    init(
        id: UUID = UUID(),
        title: String,
        sourceURL: URL,
        localFileName: String,
        thumbnailFileName: String? = nil,
        durationSeconds: TimeInterval,
        fileSizeBytes: Int64,
        quality: VideoQuality,
        mediaKind: MediaKind? = nil,
        createdAt: Date = Date(),
        isSample: Bool = false
    ) {
        self.id = id
        self.title = title
        self.sourceURL = sourceURL
        self.localFileName = localFileName
        self.thumbnailFileName = thumbnailFileName
        self.durationSeconds = durationSeconds
        self.fileSizeBytes = fileSizeBytes
        self.quality = quality
        self.mediaKind = mediaKind ?? (
            (quality == .audioOnly || localFileName.lowercased().hasSuffix(".m4a")) ? .audio : .video
        )
        self.createdAt = createdAt
        self.isSample = isSample
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let title = try container.decode(String.self, forKey: .title)
        let sourceURL = try container.decode(URL.self, forKey: .sourceURL)
        let localFileName = try container.decode(String.self, forKey: .localFileName)
        let thumbnailFileName = try container.decodeIfPresent(String.self, forKey: .thumbnailFileName)
        let durationSeconds = try container.decode(TimeInterval.self, forKey: .durationSeconds)
        let fileSizeBytes = try container.decode(Int64.self, forKey: .fileSizeBytes)
        let quality = try container.decode(VideoQuality.self, forKey: .quality)
        let decodedKind = try container.decodeIfPresent(MediaKind.self, forKey: .mediaKind)
        let createdAt = try container.decode(Date.self, forKey: .createdAt)
        let isSample = try container.decode(Bool.self, forKey: .isSample)

        self.init(
            id: id,
            title: title,
            sourceURL: sourceURL,
            localFileName: localFileName,
            thumbnailFileName: thumbnailFileName,
            durationSeconds: durationSeconds,
            fileSizeBytes: fileSizeBytes,
            quality: quality,
            mediaKind: decodedKind,
            createdAt: createdAt,
            isSample: isSample
        )
    }
}

extension VideoItem {
    /// Preview/UI placeholder items used only when the local library is empty during initial exploration.
    static let sampleItems: [VideoItem] = [
        VideoItem(
            title: "VORTEX Spatial Audio & HDR Showcase",
            sourceURL: URL(string: "https://example.com/media/vortex-showcase.mp4") ?? URL(fileURLWithPath: "/"),
            localFileName: "sample-vortex-showcase.mp4",
            durationSeconds: 214,
            fileSizeBytes: 148_500_000,
            quality: .fullHD1080p,
            mediaKind: .video,
            createdAt: Date().addingTimeInterval(-3600 * 5),
            isSample: true
        ),
        VideoItem(
            title: "Alpine Timelapse — 4K Master",
            sourceURL: URL(string: "https://example.com/media/alpine-timelapse.mp4") ?? URL(fileURLWithPath: "/"),
            localFileName: "sample-alpine-timelapse.mp4",
            durationSeconds: 372,
            fileSizeBytes: 412_300_000,
            quality: .uhd4k,
            mediaKind: .video,
            createdAt: Date().addingTimeInterval(-3600 * 28),
            isSample: true
        ),
        VideoItem(
            title: "Minimalist Studio Design Session",
            sourceURL: URL(string: "https://example.com/media/studio-session.mp4") ?? URL(fileURLWithPath: "/"),
            localFileName: "sample-studio-session.mp4",
            durationSeconds: 985,
            fileSizeBytes: 268_900_000,
            quality: .hd720p,
            mediaKind: .video,
            createdAt: Date().addingTimeInterval(-3600 * 72),
            isSample: true
        )
    ]
}
