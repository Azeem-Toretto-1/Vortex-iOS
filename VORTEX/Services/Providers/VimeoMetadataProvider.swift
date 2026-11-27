import Foundation

/// Metadata-only provider for Vimeo (`vimeo.com`) using Vimeo's official public oEmbed endpoint.
/// Vimeo does not expose downloadable video URLs without creator download permission and an
/// official OAuth flow (`video_files` capability on eligible accounts), so `isDownloadEligible` is strictly `false`.
final class VimeoMetadataProvider: VideoSourceProvider {
    let providerName = "Vimeo"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func canHandle(url: URL) -> Bool {
        guard let host = url.host?.lowercased(),
              host == "vimeo.com" || host == "www.vimeo.com" || host == "player.vimeo.com" else {
            return false
        }
        return url.pathComponents.contains { $0 != "/" }
    }

    func analyze(url: URL) async throws -> VideoAnalysisResult {
        var components = URLComponents(string: "https://vimeo.com/api/oembed.json")
        components?.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]

        guard let oembedURL = components?.url else {
            throw VortexError.invalidURL
        }

        var request = URLRequest(url: oembedURL)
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
            throw VortexError.serverUnavailable("Invalid response from Vimeo oEmbed.")
        }

        switch httpResponse.statusCode {
        case 200...299:
            break
        case 401, 403:
            throw VortexError.unsupportedSource("This Vimeo video is private or restricted and cannot be accessed.")
        case 404:
            throw VortexError.unsupportedSource("This Vimeo video could not be found.")
        default:
            throw VortexError.httpError(statusCode: httpResponse.statusCode)
        }

        let oembed: OEmbedResponse
        do {
            oembed = try JSONDecoder().decode(OEmbedResponse.self, from: data)
        } catch {
            throw VortexError.unsupportedSource("Unable to parse metadata from Vimeo oEmbed.")
        }

        let thumbnail = oembed.thumbnailURL.flatMap(URL.init(string:))

        return VideoAnalysisResult(
            sourceURL: url,
            platformName: providerName,
            suggestedTitle: oembed.title ?? "Vimeo Video",
            hostDisplayName: "vimeo.com",
            thumbnailURL: thumbnail,
            availableQualities: [],
            hasVerifiedQuality: false,
            isDownloadEligible: false,
            estimatedDurationSeconds: oembed.duration,
            isDirectMediaFile: false,
            authorizationNote: "Metadata Only: Vimeo's public oEmbed API does not expose downloadable media URLs. Downloading requires creator permission and official OAuth authorization (video_files scope on eligible accounts).",
            formatCompatibilityNote: nil
        )
    }

    private struct OEmbedResponse: Decodable {
        let title: String?
        let thumbnailURL: String?
        let duration: TimeInterval?

        enum CodingKeys: String, CodingKey {
            case title
            case thumbnailURL = "thumbnail_url"
            case duration
        }
    }
}
