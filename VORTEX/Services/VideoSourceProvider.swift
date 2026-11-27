import Foundation

/// Extensible adapter contract for authorized video source integrations.
/// Implement this protocol to add support for an authorized platform API or partner feed
/// that provides verified stream variants.
protocol VideoSourceProvider {
    var providerName: String { get }
    func canHandle(url: URL) -> Bool
    func analyze(url: URL) async throws -> VideoAnalysisResult
}

/// Inspects direct media file URLs (.mp4, .mov, .m4v, .m4a, .webm) via HTTP validation
/// without assuming multi-resolution variants or bypassing server access controls.
final class DirectMediaSourceProvider: VideoSourceProvider {
    let providerName = "Direct Media"
    private let session: URLSession
    private let supportedExtensions: Set<String> = ["mp4", "mov", "m4v", "m4a", "webm"]

    init(session: URLSession = .shared) {
        self.session = session
    }

    func canHandle(url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    func analyze(url: URL) async throws -> VideoAnalysisResult {
        let httpResponse = try await validateRemoteResource(at: url)
        let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")
        try validateContentType(contentType, fileExtension: url.pathExtension.lowercased())

        let estimatedSize = extractTotalByteLength(from: httpResponse)
        let ext = url.pathExtension.lowercased()
        let isAudioMime = contentType?.lowercased().hasPrefix("audio/") == true
        let isAudioOnly = (ext == "m4a") || isAudioMime

        let rawTitle = url.deletingPathExtension().lastPathComponent
        let cleanTitle = rawTitle
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let fallbackTitle = isAudioOnly ? "Untitled Audio" : "Untitled Video"
        let title = cleanTitle.isEmpty ? fallbackTitle : cleanTitle.capitalized
        let host = url.host ?? "Direct Source"

        return VideoAnalysisResult(
            sourceURL: url,
            suggestedTitle: title,
            hostDisplayName: host,
            availableQualities: isAudioOnly ? [.audioOnly] : [.unknown],
            hasVerifiedQuality: false,
            contentType: contentType,
            estimatedDurationSeconds: nil,
            estimatedFileSizeBytes: estimatedSize,
            isDirectMediaFile: true,
            authorizationNote: "Direct media file reachable. Ensure you have permission from the content owner or provider before downloading.",
            formatCompatibilityNote: compatibilityNote(for: ext, isAudioOnly: isAudioOnly)
        )
    }

    // MARK: - HTTP Validation

    private func validateRemoteResource(at url: URL) async throws -> HTTPURLResponse {
        var headRequest = URLRequest(url: url)
        headRequest.httpMethod = "HEAD"
        headRequest.timeoutInterval = 12

        let headResponse = try await performRequest(headRequest)

        if headResponse.statusCode == 405 || headResponse.statusCode == 501 {
            var rangeRequest = URLRequest(url: url)
            rangeRequest.httpMethod = "GET"
            rangeRequest.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            rangeRequest.timeoutInterval = 12

            let rangeResponse = try await performRequest(rangeRequest)
            guard (200...299).contains(rangeResponse.statusCode) else {
                throw VortexError.httpError(statusCode: rangeResponse.statusCode)
            }
            return rangeResponse
        }

        guard (200...299).contains(headResponse.statusCode) else {
            throw VortexError.httpError(statusCode: headResponse.statusCode)
        }

        return headResponse
    }

    private func performRequest(_ request: URLRequest) async throws -> HTTPURLResponse {
        do {
            let (_, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw VortexError.serverUnavailable("The server did not return a valid HTTP response.")
            }
            return httpResponse
        } catch let error as VortexError {
            throw error
        } catch let urlError as URLError {
            switch urlError.code {
            case .timedOut:
                throw VortexError.networkTimeout
            case .notConnectedToInternet, .networkConnectionLost:
                throw VortexError.serverUnavailable("No internet connection is available.")
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                throw VortexError.serverUnavailable("Unable to reach the media server.")
            default:
                throw VortexError.serverUnavailable(urlError.localizedDescription)
            }
        } catch {
            throw VortexError.serverUnavailable(error.localizedDescription)
        }
    }

    private func validateContentType(_ contentType: String?, fileExtension: String) throws {
        guard let rawType = contentType?.lowercased(), !rawType.isEmpty else {
            return
        }

        let mimeType = rawType.split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? rawType
        let isMediaMime = mimeType.hasPrefix("video/")
            || mimeType.hasPrefix("audio/")
            || mimeType == "application/octet-stream"
            || mimeType == "binary/octet-stream"
            || mimeType == "application/mp4"

        guard isMediaMime else {
            throw VortexError.unsupportedSource(
                "Server returned '\(mimeType)' instead of a playable media file for .\(fileExtension)."
            )
        }
    }

    private func extractTotalByteLength(from response: HTTPURLResponse) -> Int64? {
        if let contentRange = response.value(forHTTPHeaderField: "Content-Range"),
           let totalPart = contentRange.split(separator: "/").last,
           let totalBytes = Int64(totalPart.trimmingCharacters(in: .whitespaces)),
           totalBytes > 0 {
            return totalBytes
        }

        let expected = response.expectedContentLength
        return expected > 0 ? expected : nil
    }

    private func compatibilityNote(for fileExtension: String, isAudioOnly: Bool) -> String? {
        if isAudioOnly || fileExtension == "m4a" {
            return "Audio-only file. Downloadable for offline storage, but not playable in the video player."
        }
        switch fileExtension {
        case "webm":
            return "WebM can be downloaded, but AVPlayer on iOS does not natively support WebM playback without conversion or an external decoder."
        case "mp4", "mov", "m4v":
            return "Container supported by AVPlayer when encoded with standard iOS codecs (H.264/HEVC/AAC)."
        default:
            return nil
        }
    }
}
