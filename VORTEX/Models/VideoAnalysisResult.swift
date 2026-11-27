import Foundation

/// Metadata returned by an authorized video source analyzer before queuing a download.
struct VideoAnalysisResult: Identifiable, Hashable {
    let id: UUID
    let sourceURL: URL
    let platformName: String
    let suggestedTitle: String
    let hostDisplayName: String
    let thumbnailURL: URL?
    let availableQualities: [VideoQuality]
    let variantURLs: [VideoQuality: URL]
    let variantSizes: [VideoQuality: Int64]
    let hasVerifiedQuality: Bool
    let isDownloadEligible: Bool
    let contentType: String?
    let estimatedDurationSeconds: TimeInterval?
    let estimatedFileSizeBytes: Int64?
    let isDirectMediaFile: Bool
    let authorizationNote: String
    let formatCompatibilityNote: String?

    init(
        id: UUID = UUID(),
        sourceURL: URL,
        platformName: String = "Direct Media",
        suggestedTitle: String,
        hostDisplayName: String,
        thumbnailURL: URL? = nil,
        availableQualities: [VideoQuality],
        variantURLs: [VideoQuality: URL] = [:],
        variantSizes: [VideoQuality: Int64] = [:],
        hasVerifiedQuality: Bool = false,
        isDownloadEligible: Bool = true,
        contentType: String? = nil,
        estimatedDurationSeconds: TimeInterval? = nil,
        estimatedFileSizeBytes: Int64? = nil,
        isDirectMediaFile: Bool,
        authorizationNote: String,
        formatCompatibilityNote: String? = nil
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.platformName = platformName
        self.suggestedTitle = suggestedTitle
        self.hostDisplayName = hostDisplayName
        self.thumbnailURL = thumbnailURL
        self.availableQualities = availableQualities
        self.variantURLs = variantURLs
        self.variantSizes = variantSizes
        self.hasVerifiedQuality = hasVerifiedQuality
        self.isDownloadEligible = isDownloadEligible
        self.contentType = contentType
        self.estimatedDurationSeconds = estimatedDurationSeconds
        self.estimatedFileSizeBytes = estimatedFileSizeBytes
        self.isDirectMediaFile = isDirectMediaFile
        self.authorizationNote = authorizationNote
        self.formatCompatibilityNote = formatCompatibilityNote
    }

    func downloadURL(for quality: VideoQuality) -> URL {
        variantURLs[quality] ?? sourceURL
    }

    func fileSize(for quality: VideoQuality) -> Int64? {
        variantSizes[quality] ?? estimatedFileSizeBytes
    }
}
