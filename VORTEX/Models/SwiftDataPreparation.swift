import Foundation

#if canImport(SwiftData)
import SwiftData

/// Prepared SwiftData schema for iOS 17+ persistence migration.
/// VORTEX targets iOS 16.0 as its minimum deployment target, so `LocalMediaLibraryService`
/// handles persistence on iOS 16 while this model is ready for iOS 17+ adoption.
@available(iOS 17.0, *)
@Model
final class PersistedVideoRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var sourceURLString: String
    var localFileName: String
    var thumbnailFileName: String?
    var durationSeconds: Double
    var fileSizeBytes: Int64
    var qualityRawValue: String
    var createdAt: Date

    init(from item: VideoItem) {
        self.id = item.id
        self.title = item.title
        self.sourceURLString = item.sourceURL.absoluteString
        self.localFileName = item.localFileName
        self.thumbnailFileName = item.thumbnailFileName
        self.durationSeconds = item.durationSeconds
        self.fileSizeBytes = item.fileSizeBytes
        self.qualityRawValue = item.quality.rawValue
        self.createdAt = item.createdAt
    }
}
#endif
