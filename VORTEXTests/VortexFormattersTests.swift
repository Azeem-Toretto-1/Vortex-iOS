import XCTest
@testable import VORTEX

final class VortexFormattersTests: XCTestCase {
    func testDurationFormatsMinutesAndSeconds() {
        XCTAssertEqual(VortexFormatters.duration(0), "00:00")
        XCTAssertEqual(VortexFormatters.duration(65), "01:05")
        XCTAssertEqual(VortexFormatters.duration(3661), "1:01:01")
    }

    func testSpeedFormatsZeroAndPositiveValues() {
        XCTAssertEqual(VortexFormatters.speed(0), "0 KB/s")
        XCTAssertTrue(VortexFormatters.speed(1_500_000).hasSuffix("/s"))
    }
}
