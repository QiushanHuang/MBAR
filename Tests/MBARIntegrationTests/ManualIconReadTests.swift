import AppKit
import MBARCore
import XCTest
@testable import MBAR

@MainActor final class ManualIconReadTests: XCTestCase {
    func testExplicitReadOfAlwaysHiddenItemRequiresTemporaryVisibility() async throws {
        let id = "MBAR.ManualIconReadTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(["target": "always", "collected": "automatic"], forKey: "itemCategories")
        defaults.set(true, forKey: "hidingEnabled")
        let model = AppModel(iconLibrary: IconLibrary(directory: root), defaults: defaults, isAccessibilityTrusted: { true })
        XCTAssertTrue(model.shouldRevealForCapture("target"))
        XCTAssertTrue(model.shouldRevealForCapture("collected"))
        XCTAssertFalse(model.shouldRevealForCapture("ordinary"))
        XCTAssertEqual(model.policy.category("target"), .always)
        model.hideRequested = false
        XCTAssertFalse(model.shouldRevealForCapture("target"))
    }

    func testBatchCannotReuseAnExplicitReadToRevealAlwaysHiddenApplications() async throws {
        let id = "MBAR.BatchSafety." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let library = IconLibrary(directory: root.appendingPathComponent("store"))
        defer {
            library.shutdown()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }
        let app = try IconLibraryTests().fixture(root)
        let leaf = MenuItem(id: "one", bundle: app.bundle, name: "Example", title: "", pid: app.pid,
                            element: AXUIElementCreateApplication(getpid()), frame: nil)
        library.request(IconApplication(identity: app.identity, resources: app.resources, pid: app.pid, itemCount: 1, item: leaf))
        try await IconLibraryTests().settle(library)
        let runtime = HidingRuntime(available: { true }, create: { _, _ in XCTFail("Unexpected visibility change"); return nil },
                                    release: { _ in })
        let model = AppModel(hiding: HidingService(runtime: runtime), iconLibrary: library, defaults: defaults,
                             isAccessibilityTrusted: { true })
        model.items = [leaf]
        model.hideRequested = true
        model.policy = ShelfPolicy(assignments: [app.bundle: .always])
        XCTAssertTrue(library.canCaptureNative(app.bundle))
        XCTAssertTrue(model.shouldRevealForCapture(app.bundle))
        XCTAssertTrue(model.missingNativeItems.isEmpty)
        do {
            _ = try await model.readNativePreview(app.bundle, intent: .batch)
            XCTFail("Batch must not opt into visibility of Always Hide")
        } catch NativeReadError.changed {}
        XCTAssertTrue(model.layoutChangesAllowed)
        XCTAssertEqual(model.policy.category(app.bundle), .always)
    }

    private func nativeSample() throws -> NativeIconBatch {
        let data = IconLibraryTests().png(.white)
        let image = try XCTUnwrap(NSBitmapImageRep(data: data)?.cgImage)
        let bitmap = try XCTUnwrap(NativeIconQuality.bitmap(image))
        return NativeIconBatch(icons: ["item": bitmap], foundPosition: true)
    }

    func testDirectReadAvoidsOverflowAndDoesNotWaitForAnUnchangedSlot() async throws {
        let success = try nativeSample()
        var waited: [Bool] = []
        let preview = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: false, allowOverflow: true) {
            waited.append($0)
            return success
        } open: {
            XCTFail("Unexpected expansion")
            return nil
        } restore: { _ in XCTFail("Unexpected collapse"); return false }
        XCTAssertEqual(waited, [false])
        XCTAssertGreaterThan(preview.image.png.count, 0)
    }

    func testTemporarilyRevealedIconRetriesClippedImageWithoutExpandingOtherItems() async throws {
        let success = try nativeSample()
        var waited: [Bool] = []
        _ = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: true, allowOverflow: true) {
            waited.append($0)
            return waited.count == 1 ? .init(failure: "clipped", foundPosition: true) : success
        } open: { XCTFail("Should retry the same slot"); return nil }
          restore: { _ in XCTFail(); return false }
        XCTAssertEqual(waited, [true, true])
    }

    func testOnlyExplicitSnapshotMayOpenOverflowAndClosesItBeforeReturning() async throws {
        let success = try nativeSample()
        let session = SnapshotOverflow(token: UUID(), display: .zero, pid: 123)
        var events: [String] = []
        _ = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: false, allowOverflow: true) { wait in
            events.append(wait ? "settle" : "direct")
            return wait ? success : .init()
        } open: {
            events.append("expand")
            return session
        } restore: { actual in
            XCTAssertEqual(actual.token, session.token)
            events.append("close")
            return true
        }
        XCTAssertEqual(events, ["direct", "expand", "settle", "close"])
        do {
            _ = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: true, allowOverflow: false) { _ in
                NativeIconBatch()
            } open: { XCTFail("Batch must not expand overflow"); return nil }
              restore: { _ in XCTFail(); return false }
            XCTFail("A missing icon should not produce a preview")
        } catch NativeReadError.unavailable {}
    }

    func testUserExpandedOverflowIsNeverClosedWhenAnItemAppearsLate() async throws {
        let success = try nativeSample()
        var reads = 0
        _ = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: false, allowOverflow: true) { _ in
            reads += 1
            return reads == 1 ? .init() : success
        } open: { nil } restore: { _ in XCTFail("User owns this expansion"); return false }
        XCTAssertEqual(reads, 2)
    }

    func testOverflowIsRestoredWhenCancelledOrScreenCaptureFails() async throws {
        let owned = SnapshotOverflow(token: UUID(), display: .zero, pid: 1)
        var count = 0
        for cancel in [true, false] {
            do {
                _ = try await NativeIconCapture.snapshotWithFallback(id: "item", justRevealed: false, allowOverflow: true) { wait in
                    if !wait { return .init() }
                    if cancel { throw CancellationError() }
                    throw CocoaError(.fileReadUnknown)
                } open: { owned } restore: { lease in
                    XCTAssertEqual(lease.token, owned.token)
                    count += 1
                    return true
                }
                XCTFail("Unexpected success")
            } catch { XCTAssertEqual(error is CancellationError, cancel) }
        }
        XCTAssertEqual(count, 2)
        do {
            _ = try await NativeIconCapture.withOwnedOverflow(owned, restore: { _ in false }) { 1 }
            XCTFail("Cannot claim successful cleanup")
        } catch NativeReadError.overflowRestore {}
    }

    func testAcknowledgementAloneDoesNotEndTheRestoreWait() async throws {
        var missing = [false, true, false, true, true]
        try await NativeIconCapture.confirmHidden { missing.removeFirst() }
        XCTAssertTrue(missing.isEmpty)
        do {
            try await NativeIconCapture.confirmHidden(timeout: 0.01) { false }
            XCTFail("A persistent icon should be reported")
        } catch NativeReadError.restore {}
    }

    func testOverflowButtonRequiresUnambiguousSystemLabels() {
        XCTAssertEqual(MenuDiscovery.overflowExpanded(labels: ["Show Hidden Menu Bar Items"]), false)
        XCTAssertEqual(MenuDiscovery.overflowExpanded(labels: ["显示隐藏的菜单栏项目"]), false)
        XCTAssertEqual(MenuDiscovery.overflowExpanded(labels: ["Hide Menu Bar Items"]), true)
        XCTAssertEqual(MenuDiscovery.overflowExpanded(labels: ["隐藏菜单栏项"]), true)
        XCTAssertNil(MenuDiscovery.overflowExpanded(labels: ["Show Hidden Menu Bar Items", "Hide Menu Bar Items"]))
        XCTAssertNil(MenuDiscovery.overflowExpanded(labels: ["Control Center"]))
    }
}
