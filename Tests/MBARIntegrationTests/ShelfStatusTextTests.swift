import AppKit
import XCTest
@testable import MBAR

final class ShelfStatusTextTests: XCTestCase {
    @MainActor func testReadsLegacyAndCurrentClashSpeedLabels() {
        XCTAssertEqual(ShelfStatusText.rateLines(" ↑ 1.2 KB/s | ↓ 23 B/s "), ["↑ 1.2 KB/s", "↓ 23 B/s"])
        XCTAssertEqual(ShelfStatusText.rateLines("  20K/s\n 7.4M/s"), ["20K/s", "7.4M/s"])
        XCTAssertEqual(ShelfStatusText.rateLines("8GiB/s"), ["8GiB/s"])
    }

    @MainActor func testOnlyUnambiguousLiveMetricsBecomeTextArtwork() throws {
        XCTAssertEqual(ShelfStatusText.metricLines("CPU: 24.1% | 38% MEM"), ["CPU: 24.1%", "38% MEM"])
        XCTAssertEqual(ShelfStatusText.metricLines("电量 100%"), ["电量 100%"])
        XCTAssertEqual(ShelfStatusText.metricLines("memory: 0.25%"), ["memory: 0.25%"])
        XCTAssertEqual(ShelfStatusText.metricLines("↓ 12 KB/s\n↑ 1 MB/s"), ["↓ 12 KB/s", "↑ 1 MB/s"])
        for text in ["76%", "CPU 101%", "Battery 100.1%", "CPU 9% | user data", "Battery", "abc 3%", "",
                     "CPU 22% | 2 MB/s", "CPU 50%" + String(repeating: " ", count: 100)] {
            XCTAssertTrue(ShelfStatusText.metricLines(text).isEmpty, text)
        }
        let image = ShelfStatusText.render(nil, lines: ["CPU 92%"])
        XCTAssertTrue(image.isTemplate)
        XCTAssertGreaterThan(image.size.width, 20)
    }

    @MainActor func testUnavailableOrUnrecognisedStatusProducesNoOverlay() {
        for title in ["", "Clash Verge", "Profile: 17 KB/s", "5 KB/s | stale", "1B/s|2B/s|3B/s", "MEM 22%"] {
            XCTAssertTrue(ShelfStatusText.rateLines(title).isEmpty, title)
        }
    }
}
