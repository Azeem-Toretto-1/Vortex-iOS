import Foundation

/// Contract for validating and inspecting authorized video sources before downloading.
protocol VideoSourceAnalyzerProtocol {
    func analyze(urlString: String) async throws -> VideoAnalysisResult
}

/// Authorized source analyzer that validates URLs and delegates inspection
/// to registered `VideoSourceProvider` adapters without scraping or bypassing DRM.
final class AuthorizedVideoSourceAnalyzer: VideoSourceAnalyzerProtocol {
    private let providers: [VideoSourceProvider]

    init(providers: [VideoSourceProvider] = [DirectMediaSourceProvider()]) {
        self.providers = providers
    }

    func analyze(urlString: String) async throws -> VideoAnalysisResult {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw VortexError.emptyURL
        }

        guard let url = URL(string: trimmed), let host = url.host, !host.isEmpty else {
            throw VortexError.invalidURL
        }

        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "https" || scheme == "http" else {
            throw VortexError.unsupportedScheme
        }

        guard let provider = providers.first(where: { $0.canHandle(url: url) }) else {
            throw VortexError.unsupportedSource(
                "No authorized integration is configured for \(host). Only direct media URLs (.mp4, .mov, .m4v, .m4a, .webm) or authorized source providers are supported."
            )
        }

        return try await provider.analyze(url: url)
    }
}
