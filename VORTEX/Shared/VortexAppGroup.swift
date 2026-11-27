import Foundation

/// Shared identifiers and file-coordinated App Group queue between `VORTEX` and `VORTEXShareExtension`.
enum VortexAppGroup {
    static let suiteName = "group.com.vortex.app"
    static let urlScheme = "vortex"
    static let importHost = "import"
    private static let queueFileName = "shared_pending_urls.json"

    struct PendingShareRequest: Codable, Equatable, Identifiable {
        let id: UUID
        let urlString: String
        let createdAt: Date

        init(id: UUID = UUID(), urlString: String, createdAt: Date = Date()) {
            self.id = id
            self.urlString = urlString
            self.createdAt = createdAt
        }
    }

    @discardableResult
    static func enqueuePendingURL(_ url: URL, baseDirectoryURL: URL? = nil) -> Bool {
        guard let valid = SharedURLExtractor.validatedHTTPURL(from: url),
              let fileURL = queueFileURL(baseDirectoryURL: baseDirectoryURL) else {
            return false
        }

        var didEnqueue = false
        coordinateQueue(at: fileURL) { queue in
            if queue.contains(where: { $0.urlString == valid.absoluteString }) {
                return
            }
            queue.append(PendingShareRequest(urlString: valid.absoluteString))
            didEnqueue = true
        }
        return didEnqueue
    }

    static func peekNextPendingRequest(baseDirectoryURL: URL? = nil) -> PendingShareRequest? {
        guard let fileURL = queueFileURL(baseDirectoryURL: baseDirectoryURL) else { return nil }
        var nextRequest: PendingShareRequest?
        coordinateQueue(at: fileURL, readOnly: true) { queue in
            nextRequest = queue.first
        }
        return nextRequest
    }

    static func markRequestConsumed(id: UUID, baseDirectoryURL: URL? = nil) {
        guard let fileURL = queueFileURL(baseDirectoryURL: baseDirectoryURL) else { return }
        coordinateQueue(at: fileURL) { queue in
            queue.removeAll { $0.id == id }
        }
    }

    static func clearAllPendingRequests(baseDirectoryURL: URL? = nil) {
        guard let fileURL = queueFileURL(baseDirectoryURL: baseDirectoryURL) else { return }
        coordinateQueue(at: fileURL) { queue in
            queue.removeAll()
        }
    }

    static func allPendingRequests(baseDirectoryURL: URL? = nil) -> [PendingShareRequest] {
        guard let fileURL = queueFileURL(baseDirectoryURL: baseDirectoryURL) else { return [] }
        var snapshot: [PendingShareRequest] = []
        coordinateQueue(at: fileURL, readOnly: true) { queue in
            snapshot = queue
        }
        return snapshot
    }

    static func extractSharedURL(fromDeepLink deepLink: URL) -> URL? {
        guard deepLink.scheme?.lowercased() == urlScheme,
              deepLink.host?.lowercased() == importHost,
              let components = URLComponents(url: deepLink, resolvingAgainstBaseURL: false),
              let rawURL = components.queryItems?.first(where: { $0.name == "url" })?.value else {
            return nil
        }
        return SharedURLExtractor.validatedHTTPURL(from: rawURL)
    }

    // MARK: - File Coordination

    private static func queueFileURL(baseDirectoryURL: URL?) -> URL? {
        let baseDir = baseDirectoryURL ?? FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: suiteName)
        guard let baseDir else { return nil }
        if !FileManager.default.fileExists(atPath: baseDir.path) {
            try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        }
        return baseDir.appendingPathComponent(queueFileName)
    }

    private static func coordinateQueue(
        at fileURL: URL,
        readOnly: Bool = false,
        mutation: (inout [PendingShareRequest]) -> Void
    ) {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?

        let perform: (URL) -> Void = { coordinatedURL in
            var queue = loadQueue(from: coordinatedURL)
            let original = queue
            mutation(&queue)
            if !readOnly && queue != original {
                saveQueue(queue, to: coordinatedURL)
            }
        }

        if readOnly {
            coordinator.coordinate(readingItemAt: fileURL, options: [], error: &coordinationError, byAccessor: perform)
        } else {
            coordinator.coordinate(writingItemAt: fileURL, options: .forMerging, error: &coordinationError, byAccessor: perform)
        }
    }

    private static func loadQueue(from url: URL) -> [PendingShareRequest] {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PendingShareRequest].self, from: data)) ?? []
    }

    private static func saveQueue(_ queue: [PendingShareRequest], to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(queue) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
