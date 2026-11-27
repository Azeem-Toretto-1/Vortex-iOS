import XCTest
@testable import VORTEX

final class SharedURLExtractorTests: XCTestCase {
    func testAcceptsValidHTTPAndHTTPSURLs() {
        XCTAssertEqual(
            SharedURLExtractor.validatedHTTPURL(from: "https://example.com/video.mp4")?.absoluteString,
            "https://example.com/video.mp4"
        )
        XCTAssertEqual(
            SharedURLExtractor.validatedHTTPURL(from: "  http://cdn.example.com/clip.mov  ")?.absoluteString,
            "http://cdn.example.com/clip.mov"
        )
    }

    func testRejectsUnsafeAndUnsupportedSchemes() {
        XCTAssertNil(SharedURLExtractor.validatedHTTPURL(from: "file:///var/mobile/video.mp4"))
        XCTAssertNil(SharedURLExtractor.validatedHTTPURL(from: "javascript:alert(1)"))
        XCTAssertNil(SharedURLExtractor.validatedHTTPURL(from: "data:text/html,<script>alert(1)</script>"))
        XCTAssertNil(SharedURLExtractor.validatedHTTPURL(from: "ftp://example.com/video.mp4"))
        XCTAssertNil(SharedURLExtractor.validatedHTTPURL(from: "not a url"))
    }

    func testExtractsURLFromPlainTextAndIgnoresUnsafeLinks() {
        let text = "Check out this clip: https://cdn.example.com/demo.mp4 and avoid file:///etc/passwd"
        let extracted = SharedURLExtractor.extractFromText(text)
        XCTAssertEqual(extracted.map(\.absoluteString), ["https://cdn.example.com/demo.mp4"])
    }

    func testClassifyHandlesSingleDuplicateAndMultipleDistinctURLs() throws {
        let u1 = try XCTUnwrap(URL(string: "https://example.com/one.mp4"))
        let u2 = try XCTUnwrap(URL(string: "https://example.com/two.mp4"))

        XCTAssertEqual(SharedURLExtractor.classify(urls: [u1, u1]), .single(u1))
        XCTAssertEqual(SharedURLExtractor.classify(urls: [u1, u2]), .multiple([u1, u2]))
        XCTAssertEqual(SharedURLExtractor.classify(urls: []), .noneFound)
    }

    func testDeepLinkExtraction() throws {
        let deepLink = try XCTUnwrap(
            URL(string: "vortex://import?url=https%3A%2F%2Fcdn.example.com%2Fmovie.mp4%3Ftoken%3Dabc")
        )
        let extracted = VortexAppGroup.extractSharedURL(fromDeepLink: deepLink)
        XCTAssertEqual(extracted?.absoluteString, "https://cdn.example.com/movie.mp4?token=abc")
    }
}
