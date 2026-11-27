import Foundation

/// Persists download metadata (`[DownloadTaskItem]`) in local app storage across launches.
/// Temporary/expired `URLSession` resume data blobs are intentionally excluded.
final class DownloadPersistenceStore {
    private let fileManager: FileManager
    private let indexFileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileManager: FileManager = .default, baseDirectoryURL: URL? = nil) {
        self.fileManager = fileManager
        let baseDir = baseDirectoryURL ?? fileManager
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VortexMedia", isDirectory: true)
        self.indexFileURL = baseDir.appendingPathComponent("downloads_index.json")

        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        if !fileManager.fileExists(atPath: baseDir.path) {
            try? fileManager.createDirectory(at: baseDir, withIntermediateDirectories: true)
        }
    }

    func loadTasks() -> [DownloadTaskItem] {
        guard fileManager.fileExists(atPath: indexFileURL.path),
              let data = try? Data(contentsOf: indexFileURL),
              let decoded = try? decoder.decode([DownloadTaskItem].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.createdAt > $1.createdAt }
    }

    func saveTasks(_ tasks: [DownloadTaskItem]) {
        let directory = indexFileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        guard let data = try? encoder.encode(tasks) else { return }
        try? data.write(to: indexFileURL, options: .atomic)
    }
}
