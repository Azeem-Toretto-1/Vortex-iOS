import Foundation

/// Lifecycle states for a managed download task.
enum DownloadState: String, Codable, Hashable {
    case queued
    case downloading
    case paused
    case completed
    case failed
    case cancelled
}

/// Represents a download item tracked by `DownloadServiceProtocol` and persisted across launches.
struct DownloadTaskItem: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var sourceURL: URL
    var quality: VideoQuality
    var state: DownloadState
    var progress: Double
    var bytesWritten: Int64
    var totalBytes: Int64
    var speedBytesPerSecond: Double
    var localFileName: String?
    var sessionTaskIdentifier: Int?
    var statusNotice: String?
    var errorMessage: String?
    var createdAt: Date
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        sourceURL: URL,
        quality: VideoQuality,
        state: DownloadState = .queued,
        progress: Double = 0,
        bytesWritten: Int64 = 0,
        totalBytes: Int64 = 0,
        speedBytesPerSecond: Double = 0,
        localFileName: String? = nil,
        sessionTaskIdentifier: Int? = nil,
        statusNotice: String? = nil,
        errorMessage: String? = nil,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.sourceURL = sourceURL
        self.quality = quality
        self.state = state
        self.progress = progress
        self.bytesWritten = bytesWritten
        self.totalBytes = totalBytes
        self.speedBytesPerSecond = speedBytesPerSecond
        self.localFileName = localFileName
        self.sessionTaskIdentifier = sessionTaskIdentifier
        self.statusNotice = statusNotice
        self.errorMessage = errorMessage
        self.createdAt = createdAt
        self.completedAt = completedAt
    }

    var isActive: Bool {
        state == .queued || state == .downloading || state == .paused
    }
}
