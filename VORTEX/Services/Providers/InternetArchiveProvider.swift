import Foundation

/// Authorized provider for public Internet Archive (`archive.org`) video/audio items
/// using the official public Metadata API (`https://archive.org/metadata/<identifier>`).
/// Respects `is_dark`, `access-restricted-item`, and file-level `private` flags,
/// and derives quality tiers strictly from actual file metadata.
final class InternetArchiveProvider: VideoSourceProvider {
    let providerName = "Internet Archive"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func canHandle(url: URL) -> Bool {
        guard let host = url.host?.lowercased(),
              host == "archive.org" || host.hasSuffix(".archive.org") else {
            return false
        }
        return extractIdentifier(from: url) != nil
    }

    func analyze(url: URL) async throws -> VideoAnalysisResult {
        guard let identifier = extractIdentifier(from: url),
              let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let metadataURL = URL(string: "https://archive.org/metadata/\(encodedIdentifier)") else {
            throw VortexError.invalidURL
        }

        var request = URLRequest(url: metadataURL)
        request.timeoutInterval = 12

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let urlError as URLError {
            if urlError.code == .timedOut { throw VortexError.networkTimeout }
            throw VortexError.serverUnavailable(urlError.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw VortexError.serverUnavailable("Invalid response from Internet Archive.")
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw VortexError.httpError(statusCode: httpResponse.statusCode)
        }

        let decoded: MetadataResponse
        do {
            decoded = try JSONDecoder().decode(MetadataResponse.self, from: data)
        } catch {
            throw VortexError.unsupportedSource("Unable to parse metadata from Internet Archive.")
        }

        let thumbnailURL = URL(string: "https://archive.org/services/img/\(encodedIdentifier)")

        if decoded.isDark == true || decoded.metadata?.isRestricted == true {
            return VideoAnalysisResult(
                sourceURL: url,
                platformName: providerName,
                suggestedTitle: decoded.metadata?.title ?? identifier,
                hostDisplayName: "archive.org",
                thumbnailURL: thumbnailURL,
                availableQualities: [],
                hasVerifiedQuality: false,
                isDownloadEligible: false,
                isDirectMediaFile: false,
                authorizationNote: "This Internet Archive item is access-restricted and cannot be downloaded.",
                formatCompatibilityNote: nil
            )
        }

        let mediaFiles = (decoded.files ?? []).filter { file in
            guard let name = file.name,
                  !name.isEmpty,
                  !name.contains(".."),
                  file.isPrivate != true else {
                return false
            }
            let lower = name.lowercased()
            return lower.hasSuffix(".mp4") || lower.hasSuffix(".mov") || lower.hasSuffix(".m4v") || lower.hasSuffix(".m4a")
        }

        var variantURLs: [VideoQuality: URL] = [:]
        var variantSizes: [VideoQuality: Int64] = [:]
        var hasVerifiedQuality = false
        var primaryDuration: TimeInterval?

        for file in mediaFiles {
            guard let name = file.name,
                  let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let downloadURL = URL(string: "https://archive.org/download/\(encodedIdentifier)/\(encodedName)") else {
                continue
            }

            let isAudio = name.lowercased().hasSuffix(".m4a")
            let quality: VideoQuality = isAudio ? .audioOnly : Self.quality(fromHeight: file.heightValue)
            if !isAudio && quality != .unknown {
                hasVerifiedQuality = true
            }
            if variantURLs[quality] == nil {
                variantURLs[quality] = downloadURL
                if let size = file.sizeBytes, size > 0 {
                    variantSizes[quality] = size
                }
            }
            if primaryDuration == nil, let length = file.lengthSeconds, length.isFinite, length > 0 {
                primaryDuration = length
            }
        }

        let sortOrder: [VideoQuality] = [.uhd4k, .fullHD1080p, .hd720p, .sd480p, .unknown, .audioOnly]
        let orderedQualities = sortOrder.filter { variantURLs[$0] != nil }

        guard !orderedQualities.isEmpty else {
            return VideoAnalysisResult(
                sourceURL: url,
                platformName: providerName,
                suggestedTitle: decoded.metadata?.title ?? identifier,
                hostDisplayName: "archive.org",
                thumbnailURL: thumbnailURL,
                availableQualities: [],
                hasVerifiedQuality: false,
                isDownloadEligible: false,
                isDirectMediaFile: false,
                authorizationNote: "Metadata Only: No iOS-compatible MP4/MOV/M4V/M4A files are exposed for this Internet Archive item.",
                formatCompatibilityNote: nil
            )
        }

        let firstQuality = orderedQualities[0]
        let isAudioOnlyItem = orderedQualities == [.audioOnly]

        return VideoAnalysisResult(
            sourceURL: url,
            platformName: providerName,
            suggestedTitle: decoded.metadata?.title ?? identifier,
            hostDisplayName: "archive.org",
            thumbnailURL: thumbnailURL,
            availableQualities: orderedQualities,
            variantURLs: variantURLs,
            variantSizes: variantSizes,
            hasVerifiedQuality: hasVerifiedQuality,
            isDownloadEligible: true,
            contentType: isAudioOnlyItem ? "audio/mp4" : "video/mp4",
            estimatedDurationSeconds: primaryDuration,
            estimatedFileSizeBytes: variantSizes[firstQuality],
            isDirectMediaFile: false,
            authorizationNote: "Official Internet Archive Metadata API. Public visibility does not guarantee copyright permission; verify the item's license before downloading.",
            formatCompatibilityNote: isAudioOnlyItem
                ? "Audio-only file. Downloadable for offline storage, but not playable in the video player."
                : "MP4/MOV/M4V container supported by AVPlayer when encoded with H.264/HEVC/AAC."
        )
    }

    private func extractIdentifier(from url: URL) -> String? {
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count >= 2,
              components[0] == "details" || components[0] == "download" else {
            return nil
        }
        let identifier = components[1]
        guard !identifier.isEmpty, identifier != ".", identifier != "..", !identifier.contains("..") else {
            return nil
        }
        return identifier
    }

    private static func quality(fromHeight height: Int?) -> VideoQuality {
        guard let height, height > 0 else { return .unknown }
        switch height {
        case 2160...: return .uhd4k
        case 1080..<2160: return .fullHD1080p
        case 720..<1080: return .hd720p
        case 480..<720: return .sd480p
        default: return .unknown
        }
    }

    // MARK: - API Models

    private struct MetadataResponse: Decodable {
        let isDark: Bool?
        let metadata: ItemMetadata?
        let files: [ArchiveFile]?

        enum CodingKeys: String, CodingKey {
            case isDark = "is_dark"
            case metadata
            case files
        }
    }

    private struct ItemMetadata: Decodable {
        let title: String?
        let accessRestrictedItem: String?

        var isRestricted: Bool {
            accessRestrictedItem?.lowercased() == "true"
        }

        enum CodingKeys: String, CodingKey {
            case title
            case accessRestrictedItem = "access-restricted-item"
        }
    }

    private struct ArchiveFile: Decodable {
        let name: String?
        let size: String?
        let length: String?
        let height: String?
        let isPrivateString: String?

        var isPrivate: Bool {
            isPrivateString?.lowercased() == "true"
        }

        var sizeBytes: Int64? {
            size.flatMap(Int64.init)
        }

        var heightValue: Int? {
            height.flatMap(Int.init)
        }

        var lengthSeconds: TimeInterval? {
            guard let raw = length?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return nil
            }
            if let numeric = TimeInterval(raw) {
                return numeric
            }
            let parts = raw.split(separator: ":").compactMap { TimeInterval($0) }
            if parts.count == 2 {
                return parts[0] * 60 + parts[1]
            }
            if parts.count == 3 {
                return parts[0] * 3600 + parts[1] * 60 + parts[2]
            }
            return nil
        }

        enum CodingKeys: String, CodingKey {
            case name
            case size
            case length
            case height
            case isPrivateString = "private"
        }
    }
}
