import XCTest
import CoreGraphics
@testable import MBARCore
final class ShelfPolicyTests: XCTestCase {
    func testEntryClickBelongsToToggleNotOutsideDismissal() {
        let anchor = CGRect(x: -900, y: 960, width: 28, height: 22)
        XCTAssertTrue(ShelfDismissal.isEntryClick(CGPoint(x: -886, y: 970), anchor: anchor))
        XCTAssertFalse(ShelfDismissal.isEntryClick(CGPoint(x: -820, y: 970), anchor: anchor))
        XCTAssertFalse(ShelfDismissal.isEntryClick(CGPoint(x: -886, y: 950), anchor: anchor))
        XCTAssertFalse(ShelfDismissal.isEntryClick(CGPoint(x: -886, y: 970), anchor: nil))
    }
    func testLegacyChoicesMigrateToAutomaticWithoutOverwritingExplicitCategories() {
        let policy = ShelfPolicy(assignments: ["a": .always, "c": .visible], legacySelected: ["a", "b", "c"])
        XCTAssertEqual(policy.category("a"), .always)
        XCTAssertEqual(policy.category("b"), .automatic)
        XCTAssertEqual(policy.category("c"), .visible)
        XCTAssertEqual(policy.automatic, ["b"])
    }
    func testAlwaysHiddenNeverEntersOrdinaryShelfOrCaptureReveal() {
        let policy = ShelfPolicy(assignments: ["a": .automatic, "b": .always, "c": .visible])
        XCTAssertEqual(policy.automatic, ["a"])
        XCTAssertEqual(policy.hidden, ["a", "b"])
        // Loading icons must never temporarily reveal the automatic section.
        XCTAssertEqual(policy.hiddenWhileCapturing(), ["a", "b"])
        XCTAssertEqual(policy.hiddenWhileOpening("a"), ["b"])
        XCTAssertEqual(policy.hiddenWhileOpening("b"), ["a"])
    }
    func testShowAllOrNewSessionRejectsLateCaptureAndRehide() {
        var session = SnapshotSession()
        let old = session.begin()
        XCTAssertTrue(session.accepts(old))
        session.cancel()
        XCTAssertFalse(session.accepts(old))
        let next = session.begin()
        XCTAssertFalse(session.accepts(old))
        XCTAssertTrue(session.accepts(next))
    }
    func testOneRowKeepsWideStatusReadoutsAndPinsSpaceForSettings() {
        XCTAssertEqual(ShelfMetrics.height, 36)
        XCTAssertGreaterThan(ShelfMetrics.itemWidth(CGSize(width: 120, height: 30)), 80)
        XCTAssertEqual(ShelfMetrics.width(itemWidths: Array(repeating: 40, count: 30), available: 400), 400)
        XCTAssertGreaterThanOrEqual(ShelfMetrics.width(itemWidths: [], available: 400), 36)
    }
    func testCropUsesDisplayRelativeRetinaCoordinatesAndRejectsOffscreen() {
        let display = CGRect(x: -1512, y: 458, width: 1512, height: 982)
        let item = CGRect(x: -1400, y: 458, width: 40, height: 33)
        XCTAssertEqual(SnapshotCrop.rect(item: item, display: display, scale: 2), CGRect(x: 224, y: 0, width: 80, height: 66))
        XCTAssertNil(SnapshotCrop.rect(item: item.offsetBy(dx: -300, dy: 0), display: display, scale: 2))
        XCTAssertNil(SnapshotCrop.rect(item: item.offsetBy(dx: 0, dy: 200), display: display, scale: 2))
    }

    func testLiveCaptureUsesOneBoundedStripWithExactlyTheSamePerIconPixels() throws {
        let display = CGRect(x: -1512, y: 458, width: 1512, height: 982)
        let left = CGRect(x: -245.5, y: 458, width: 25.5, height: 33)
        let right = CGRect(x: -102, y: 460, width: 28.25, height: 31.25)
        let outside = CGRect(x: 0, y: 458, width: 28, height: 33)
        for scale: CGFloat in [1, 1.5, 2] {
            let live = try XCTUnwrap(SnapshotStrip(items: [right, left, outside], display: display, scale: scale))
            let full = try XCTUnwrap(SnapshotStrip(items: [right, left], display: display, scale: scale, fullWidth: true))
            XCTAssertLessThan(live.pixels.width, full.pixels.width * 0.12)
            XCTAssertEqual(live.sourceRect, live.sourceRect.integral)
            XCTAssertEqual(full.sourceRect.width, display.width)
            XCTAssertEqual(live.sourceRect.maxY, full.sourceRect.maxY)
            XCTAssertNil(live.crop(for: outside))
            XCTAssertNil(live.crop(for: left.offsetBy(dx: -500, dy: 0)))
            for item in [left, right] {
                let crop = try XCTUnwrap(live.crop(for: item))
                XCTAssertEqual(crop.offsetBy(dx: live.pixels.minX, dy: 0), full.crop(for: item))
                XCTAssertEqual(crop, crop.integral)
                XCTAssertTrue(CGRect(origin: .zero, size: live.pixels.size).contains(crop))
            }
        }
        XCTAssertNil(SnapshotStrip(items: [], display: display, scale: 2))
        XCTAssertNil(SnapshotStrip(items: [outside], display: display, scale: 2))
        XCTAssertNil(SnapshotStrip(items: [left], display: display, scale: .nan))
    }
}
