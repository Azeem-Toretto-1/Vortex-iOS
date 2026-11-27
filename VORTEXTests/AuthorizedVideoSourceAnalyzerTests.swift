import XCTest
@testable import VORTEX

final class AuthorizedVideoSourceAnalyzerTests: XCTestCase {
    private final class MockURLProtocol: URLProtocol {
        static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let handler = Self.requestHandler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }

            do {
                let (response, data) = try handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    private func makeMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    func testEmptyURLThrowsEmptyURLError() async {
        let analyzer = AuthorizedVideoSourceAnalyzer()
        do {
            _ = try await analyzer.analyze(urlString: "   ")
            XCTFail("Expected VortexError.emptyURL")
        } catch let error as VortexError {
            XCTAssertEqual(error, .emptyURL)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testInvalidURLThrowsInvalidURLError() async {
        let analyzer = AuthorizedVideoSourceAnalyzer()
        do {
            _ = try await analyzer.analyze(urlString: "not a valid url")
            XCTFail("Expected VortexError.invalidURL")
        } catch let error as VortexError {
            XCTAssertEqual(error, .invalidURL)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnsupportedSchemeThrowsUnsupportedSchemeError() async {
        let analyzer = AuthorizedVideoSourceAnalyzer()
        do {
            _ = try await analyzer.analyze(urlString: "ftp://example.com/video.mp4")
            XCTFail("Expected VortexError.unsupportedScheme")
        } catch let error as VortexError {
            XCTAssertEqual(error, .unsupportedScheme)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnsupportedNonDirectSourceThrowsUnsupportedSourceError() async {
        let analyzer = AuthorizedVideoSourceAnalyzer()
        do {
            _ = try await analyzer.analyze(urlString: "https://example.com/watch?v=12345")
            XCTFail("Expected VortexError.unsupportedSource")
        } catch let error as VortexError {
            if case .unsupportedSource = error {
                // Expected
            } else {
                XCTFail("Expected .unsupportedSource, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testDirectMP4Head200ReportsSingleUnknownQualityAndContentLength() async throws {
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "HEAD")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: [
                    "Content-Type": "video/mp4",
                    "Content-Length": "10485760"
                ]
            )!
            return (response, Data())
        }

        let provider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://cdn.example.com/demo-clip.mp4")

        XCTAssertEqual(result.availableQualities, [.unknown])
        XCTAssertFalse(result.hasVerifiedQuality)
        XCTAssertEqual(result.estimatedFileSizeBytes, 10_485_760)
        XCTAssertEqual(result.contentType, "video/mp4")
    }

    func testDirectMP4Head405FallsBackToRangeGet206() async throws {
        var methods: [String] = []
        MockURLProtocol.requestHandler = { request in
            methods.append(request.httpMethod ?? "")
            if request.httpMethod == "HEAD" {
                let response = HTTPURLResponse(url: request.url!, statusCode: 405, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            } else {
                XCTAssertEqual(request.value(forHTTPHeaderField: "Range"), "bytes=0-0")
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 206,
                    httpVersion: "HTTP/1.1",
                    headerFields: [
                        "Content-Type": "video/mp4",
                        "Content-Range": "bytes 0-0/5242880"
                    ]
                )!
                return (response, Data([0x00]))
            }
        }

        let provider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://cdn.example.com/clip.mp4")

        XCTAssertEqual(methods, ["HEAD", "GET"])
        XCTAssertEqual(result.estimatedFileSizeBytes, 5_242_880)
        XCTAssertEqual(result.availableQualities, [.unknown])
    }

    func testHTMLResponseIsRejectedForMP4URL() async {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/html; charset=utf-8"]
            )!
            return (response, Data())
        }

        let provider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])

        do {
            _ = try await analyzer.analyze(urlString: "https://cdn.example.com/clip.mp4")
            XCTFail("Expected VortexError.unsupportedSource")
        } catch let error as VortexError {
            if case .unsupportedSource = error {
                // Expected
            } else {
                XCTFail("Expected .unsupportedSource, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func test404ResponseThrowsHTTPError() async {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let provider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])

        do {
            _ = try await analyzer.analyze(urlString: "https://cdn.example.com/missing.mp4")
            XCTFail("Expected VortexError.httpError(statusCode: 404)")
        } catch let error as VortexError {
            XCTAssertEqual(error, .httpError(statusCode: 404))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testTimeoutThrowsNetworkTimeout() async {
        MockURLProtocol.requestHandler = { _ in
            throw URLError(.timedOut)
        }

        let provider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])

        do {
            _ = try await analyzer.analyze(urlString: "https://cdn.example.com/slow.mp4")
            XCTFail("Expected VortexError.networkTimeout")
        } catch let error as VortexError {
            XCTAssertEqual(error, .networkTimeout)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCustomProviderCanReturnMultipleVerifiedQualities() async throws {
        struct StubProvider: VideoSourceProvider {
            let providerName = "Stub"
            func canHandle(url: URL) -> Bool { url.host == "cdn.authorized.example" }
            func analyze(url: URL) async throws -> VideoAnalysisResult {
                VideoAnalysisResult(
                    sourceURL: url,
                    suggestedTitle: "Authorized Clip",
                    hostDisplayName: "cdn.authorized.example",
                    availableQualities: [.fullHD1080p, .hd720p],
                    hasVerifiedQuality: true,
                    isDirectMediaFile: true,
                    authorizationNote: "Authorized test provider"
                )
            }
        }

        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [StubProvider()])
        let result = try await analyzer.analyze(urlString: "https://cdn.authorized.example/stream/123")
        XCTAssertEqual(result.suggestedTitle, "Authorized Clip")
        XCTAssertTrue(result.hasVerifiedQuality)
        XCTAssertEqual(result.availableQualities, [.fullHD1080p, .hd720p])
    }

    func testInternetArchiveProviderParsesVerifiedVariantsAndThumbnail() async throws {
        let json = """
        {
          "is_dark": false,
          "metadata": { "title": "Apollo 11 Launch" },
          "files": [
            { "name": "apollo_1080.mp4", "size": "2048000", "length": "120.5", "height": "1080" },
            { "name": "apollo_720.mp4", "size": "1024000", "length": "120.5", "height": "720" }
          ]
        }
        """
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://archive.org/metadata/apollo-11-launch")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let provider = InternetArchiveProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://archive.org/details/apollo-11-launch")

        XCTAssertEqual(result.platformName, "Internet Archive")
        XCTAssertEqual(result.suggestedTitle, "Apollo 11 Launch")
        XCTAssertFalse(result.isDownloadEligible)
        XCTAssertTrue(result.hasVerifiedQuality)
        XCTAssertEqual(result.availableQualities, [.fullHD1080p, .hd720p])
        XCTAssertEqual(
            result.downloadURL(for: .hd720p).absoluteString,
            "https://archive.org/download/apollo-11-launch/apollo_720.mp4"
        )
        XCTAssertEqual(result.fileSize(for: .hd720p), 1_024_000)
        XCTAssertEqual(result.thumbnailURL?.absoluteString, "https://archive.org/services/img/apollo-11-launch")
    }

    func testInternetArchiveRestrictedItemIsMarkedNotDownloadEligible() async throws {
        let json = """
        {
          "is_dark": false,
          "metadata": { "title": "Restricted Film", "access-restricted-item": "true" },
          "files": []
        }
        """
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let provider = InternetArchiveProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://archive.org/details/restricted-film")

        XCTAssertFalse(result.isDownloadEligible)
        XCTAssertTrue(result.availableQualities.isEmpty)
    }

    func testInternetArchivePrivateFilesAndSub480pHeightAndFilenameEncoding() async throws {
        let json = """
        {
          "is_dark": false,
          "metadata": { "title": "Mixed Archive" },
          "files": [
            { "name": "secret_1080.mp4", "size": "5000000", "height": "1080", "private": "true" },
            { "name": "my clip (1).mp4", "size": "123456", "length": "02:15", "height": "360" }
          ]
        }
        """
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let provider = InternetArchiveProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://archive.org/details/mixed-archive")

        XCTAssertFalse(result.isDownloadEligible)
        // Private 1080p file must be excluded; 360p must NOT be fabricated as 480p
        XCTAssertEqual(result.availableQualities, [.unknown])
        XCTAssertFalse(result.hasVerifiedQuality)
        XCTAssertEqual(result.estimatedDurationSeconds, 135)
        XCTAssertEqual(
            result.downloadURL(for: .unknown).absoluteString,
            "https://archive.org/download/mixed-archive/my%20clip%20(1).mp4"
        )
    }

    func testInternetArchiveMalformedJSONThrowsUnsupportedSource() async {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data("not-json".utf8))
        }

        let provider = InternetArchiveProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])

        do {
            _ = try await analyzer.analyze(urlString: "https://archive.org/details/bad-json")
            XCTFail("Expected VortexError.unsupportedSource")
        } catch let error as VortexError {
            if case .unsupportedSource = error {
                // Expected
            } else {
                XCTFail("Expected .unsupportedSource, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testVimeoPrivate403ThrowsUnsupportedSource() async {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let provider = VimeoMetadataProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])

        do {
            _ = try await analyzer.analyze(urlString: "https://vimeo.com/999999")
            XCTFail("Expected VortexError.unsupportedSource")
        } catch let error as VortexError {
            if case .unsupportedSource = error {
                // Expected
            } else {
                XCTFail("Expected .unsupportedSource, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testDirectMediaAuthorizationMessagingAndDownloadEligibilityGate() async throws {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "video/mp4", "Content-Length": "1000"]
            )!
            return (response, Data())
        }

        let directProvider = DirectMediaSourceProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [
            InternetArchiveProvider(session: makeMockSession()),
            VimeoMetadataProvider(session: makeMockSession()),
            directProvider
        ])

        let result = try await analyzer.analyze(urlString: "https://cdn.example.com/demo.mp4")
        XCTAssertTrue(result.authorizationNote.contains("permission"))
        XCTAssertFalse(result.hasVerifiedQuality)

        // Unsupported platform (YouTube) must be rejected cleanly
        do {
            _ = try await analyzer.analyze(urlString: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
            XCTFail("Expected unsupportedSource")
        } catch let error as VortexError {
            if case .unsupportedSource = error {
                // Expected
            } else {
                XCTFail("Expected .unsupportedSource, got \(error)")
            }
        }
    }

    @MainActor
    func testDownloadServiceBlocksMetadataOnlyAnalysisResult() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let library = LocalMediaLibraryService(baseDirectoryURL: tempDir, seedSamplesIfEmpty: false)
        let store = DownloadPersistenceStore(baseDirectoryURL: tempDir)
        let service = URLSessionDownloadService(
            mediaLibrary: library,
            settings: SettingsService(),
            storageService: LocalStorageService(),
            persistenceStore: store
        )

        let vimeoURL = try XCTUnwrap(URL(string: "https://vimeo.com/123456"))
        let metadataOnly = VideoAnalysisResult(
            sourceURL: vimeoURL,
            platformName: "Vimeo",
            suggestedTitle: "Reel",
            hostDisplayName: "vimeo.com",
            availableQualities: [],
            isDownloadEligible: false,
            isDirectMediaFile: false,
            authorizationNote: "Metadata Only"
        )

        service.enqueueDownload(from: metadataOnly, quality: .unknown)
        XCTAssertTrue(service.tasks.isEmpty)

        // Internet Archive metadata-only result must also be rejected by DownloadService
        let archiveURL = try XCTUnwrap(URL(string: "https://archive.org/details/apollo-11-launch"))
        let archiveVariant = try XCTUnwrap(URL(string: "https://archive.org/download/apollo-11-launch/apollo_720.mp4"))
        let archiveResult = VideoAnalysisResult(
            sourceURL: archiveURL,
            platformName: "Internet Archive",
            suggestedTitle: "Apollo 11 Launch",
            hostDisplayName: "archive.org",
            availableQualities: [.hd720p],
            variantURLs: [.hd720p: archiveVariant],
            hasVerifiedQuality: true,
            isDownloadEligible: false,
            isDirectMediaFile: false,
            authorizationNote: "Metadata Only"
        )
        service.enqueueDownload(from: archiveResult, quality: .hd720p)
        XCTAssertTrue(service.tasks.isEmpty)
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testVimeoMetadataProviderIsStrictlyMetadataOnly() async throws {
        let json = """
        {
          "title": "Design Reel",
          "thumbnail_url": "https://i.vimeocdn.com/video/123.jpg",
          "duration": 95
        }
        """
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(json.utf8))
        }

        let provider = VimeoMetadataProvider(session: makeMockSession())
        let analyzer = AuthorizedVideoSourceAnalyzer(providers: [provider])
        let result = try await analyzer.analyze(urlString: "https://vimeo.com/123456789")

        XCTAssertEqual(result.platformName, "Vimeo")
        XCTAssertEqual(result.suggestedTitle, "Design Reel")
        XCTAssertFalse(result.isDownloadEligible)
        XCTAssertTrue(result.availableQualities.isEmpty)
        XCTAssertEqual(result.thumbnailURL?.absoluteString, "https://i.vimeocdn.com/video/123.jpg")
    }
}
