import Foundation
import Combine

/// Persisted playback position and completion state for an offline video.
struct PlaybackProgressRecord: Codable, Equatable {
    let videoID: UUID
    var positionSeconds: TimeInterval
    var durationSeconds: TimeInterval
    var isCompleted: Bool
    var updatedAt: Date

    var progressFraction: Double {
        guard durationSeconds > 0, positionSeconds.isFinite else { return 0 }
        return min(1.0, max(0.0, positionSeconds / durationSeconds))
    }
}

/// Contract for persisting and querying per-video offline playback progress.
@MainActor
protocol PlaybackProgressStoreProtocol: AnyObject {
    var recordsPublisher: Published<[UUID: PlaybackProgressRecord]>.Publisher { get }
    var records: [UUID: PlaybackProgressRecord] { get }

    func progress(for videoID: UUID) -> PlaybackProgressRecord?
    func resumePosition(for videoID: UUID) -> TimeInterval?
    func saveProgress(videoID: UUID, positionSeconds: TimeInterval, durationSeconds: TimeInterval, isCompleted: Bool)
    func removeProgress(for videoID: UUID)
    func clearAll()
}

/// FileManager-backed atomic JSON store for offline playback positions.
@MainActor
final class LocalPlaybackProgressStore: ObservableObject, PlaybackProgressStoreProtocol {
    @Published private(set) var records: [UUID: PlaybackProgressRecord] = [:]
    var recordsPublisher: Published<[UUID: PlaybackProgressRecord]>.Publisher { $records }

    private let fileManager: FileManager
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileManager: FileManager = .default, baseDirectoryURL: URL? = nil) {
        self.fileManager = fileManager
        let baseDir = baseDirectoryURL ?? fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VortexMedia", isDirectory: true)
        self.fileURL = baseDir.appendingPathComponent("playback_progress.json")

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        if !fileManager.fileExists(atPath: baseDir.path) {
            try? fileManager.createDirectory(at: baseDir, withIntermediateDirectories: true)
        }
        loadRecords()
    }

    func progress(for videoID: UUID) -> PlaybackProgressRecord? {
        records[videoID]
    }

    /// Returns a valid resume timestamp, or `nil` if the video was already completed or has no meaningful progress.
    func resumePosition(for videoID: UUID) -> TimeInterval? {
        guard let record = records[videoID], !record.isCompleted else {
            return nil
        }
        guard record.positionSeconds.isFinite, record.positionSeconds > 1.0 else {
            return nil
        }
        if record.durationSeconds > 0 && record.positionSeconds >= record.durationSeconds {
            return nil
        }
        return record.positionSeconds
    }

    func saveProgress(
        videoID: UUID,
        positionSeconds: TimeInterval,
        durationSeconds: TimeInterval,
        isCompleted: Bool
    ) {
        let safeDuration = (durationSeconds.isFinite && durationSeconds > 0) ? durationSeconds : 0
        var safePosition = (positionSeconds.isFinite && positionSeconds >= 0) ? positionSeconds : 0
        if safeDuration > 0 {
            safePosition = min(safePosition, safeDuration)
        }

        let nearEndThreshold = max(safeDuration * 0.98, safeDuration - 2.0)
        let completed = isCompleted || (safeDuration > 0 && safePosition >= nearEndThreshold)

        let record = PlaybackProgressRecord(
            videoID: videoID,
            positionSeconds: completed ? safeDuration : safePosition,
            durationSeconds: safeDuration,
            isCompleted: completed,
            updatedAt: Date()
        )

        records[videoID] = record
        persistRecords()
    }

    func removeProgress(for videoID: UUID) {
        guard records.removeValue(forKey: videoID) != nil else { return }
        persistRecords()
    }

    func clearAll() {
        records.removeAll()
        persistRecords()
    }

    private func loadRecords() {
        guard fileManager.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode([PlaybackProgressRecord].self, from: data) else {
            records = [:]
            return
        }
        records = Dictionary(uniqueKeysWithValues: decoded.map { ($0.videoID, $0) })
    }

    private func persistRecords() {
        let directory = fileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let values = Array(records.values)
        guard let data = try? encoder.encode(values) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
