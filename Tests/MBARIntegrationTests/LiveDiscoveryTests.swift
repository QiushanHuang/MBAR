import AppKit
import MBARCore
import ScreenCaptureKit
import XCTest
@testable import MBAR

@MainActor final class LiveDiscoveryTests: XCTestCase {
    private func item(_ name: String, pid: pid_t = 121) -> MenuItem {
        MenuItem(id: name + "#0", bundle: name, name: name, title: name,
                 pid: pid, element: AXUIElementCreateApplication(pid), frame: nil)
    }

    private func withModel(scan: ((@escaping (MenuSnapshot) -> Void) -> Void)? = nil,
                           _ run: (AppModel, UserDefaults) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: root.lastPathComponent))
        let library = IconLibrary(directory: root)
        let hiding = HidingService(runtime: HidingRuntime(available: { true }, create: { _, callback in
            callback(nil)
            return NSObject()
        }, release: { _ in }))
        let model = AppModel(hiding: hiding, iconLibrary: library, defaults: defaults,
                             isAccessibilityTrusted: { true }, scanMenuItems: scan)
        defer {
            model.shutdown()
            defaults.removePersistentDomain(forName: root.lastPathComponent)
            try? FileManager.default.removeItem(at: root)
        }
        try await run(model, defaults)
    }

    func testManualRescanDuringDiscoveryCoalescesAndDiscardsOutdatedResult() async throws {
        var completions: [(MenuSnapshot) -> Void] = []
        try await withModel(scan: { completions.append($0) }) { model, _ in
            var callbacks = 0
            model.refresh { callbacks += 1 }
            model.refreshContents()
            model.refreshContents()
            XCTAssertEqual(completions.count, 1)
            completions[0](MenuSnapshot(items: [item("outdated")]))
            XCTAssertTrue(model.items.isEmpty)
            XCTAssertTrue(model.refreshing)
            XCTAssertEqual(callbacks, 0)
            XCTAssertEqual(completions.count, 2)
            completions[1](MenuSnapshot(items: [item("current")]))
            XCTAssertEqual(model.items.map(\.bundle), ["current"])
            XCTAssertEqual(callbacks, 1)
            XCTAssertFalse(model.refreshing)
            model.refreshContents()
            completions[2](MenuSnapshot(items: [], error: "Unavailable"))
            XCTAssertEqual(model.error, "Unavailable")
            XCTAssertEqual(model.items.map(\.bundle), ["current"])
            model.refreshContents()
            completions[3](MenuSnapshot(items: [item("recovered")]))
            XCTAssertNil(model.error)
            XCTAssertEqual(model.items.map(\.bundle), ["recovered"])
        }
    }

    func testRescanReevaluatesUnchangedAutoFileWhenNewVariantAppears() async throws {
        let fixture = IconLibraryTests()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = root.appendingPathComponent("store")
        let app = try fixture.fixture(root)
        let library = IconLibrary(directory: store)
        defer { library.shutdown(); try? FileManager.default.removeItem(at: root) }
        library.request(app)
        try await fixture.settle(library)
        XCTAssertEqual(library.entry(app.bundle).state, .automatic)
        let previous = try XCTUnwrap(library.entry(app.bundle).image)
        try fixture.png(.blue).write(to: app.resources.appendingPathComponent("tray/trayActiveTemplate.png"))
        library.scanCandidates(app.bundle, force: true)
        XCTAssertTrue(library.entry(app.bundle).image === previous)
        try await fixture.settle(library)
        XCTAssertEqual(library.entry(app.bundle).state, .needsSelection)
        XCTAssertEqual(library.entry(app.bundle).candidates.count, 2)
        XCTAssertNil(try IconMappingStore(directory: store).mapping(for: app.identity.key))
        let candidate = try XCTUnwrap(library.entry(app.bundle).candidates.first)
        try await library.choose(candidate, mode: .template, bundle: app.bundle)
        try await fixture.settle(library)
        library.scanCandidates(app.bundle, force: true)
        try await fixture.settle(library)
        XCTAssertEqual(library.entry(app.bundle).state, .userSelected)
        XCTAssertEqual(library.entry(app.bundle).mapping?.locator, candidate.locator)
    }

    func testOnlyUnambiguousCompactStatusGlyphsCanBeAutomatic() {
        func entry(_ path: String, compact: Bool = true) -> IconEvidence {
            IconEvidence(path: path, digest: path, transparent: true, menuSized: true, compactGlyph: compact)
        }
        for name in ["statusitem.png", "menuExtra@2x.png", "systemtray.png", "StatusBarIcon.tiff"] {
            XCTAssertEqual(IconRanker.automaticIndex([entry(name)], complete: true, itemCount: 1), 0, name)
        }
        for name in ["logo.png", "statusitemDisabled.png", "menuExtraDark.png", "statusBarPreview.png"] {
            XCTAssertNil(IconRanker.automaticIndex([entry(name)], complete: true, itemCount: 1), name)
        }
        XCTAssertNil(IconRanker.automaticIndex([entry("StatusItem.png", compact: false)], complete: true, itemCount: 1))
        XCTAssertNil(IconRanker.automaticIndex([entry("statusitem.png"), entry("menuExtra.png")], complete: true, itemCount: 1))
        XCTAssertTrue(IconEvidence(path: "Widget", digest: "", transparent: true, menuSized: true,
                                   declaredTemplate: true).worthInspecting)
    }

    func testFreshStatusValuesHavePriorityOnlyForRecognizedMetrics() {
        func title(_ fields: [String: String]) -> String { MenuDiscovery.displayTitle(fallback: "App", fields: fields) }
        XCTAssertEqual(title([kAXTitleAttribute: "App", kAXDescriptionAttribute: "CPU Usage 45%"]), "CPU Usage 45%")
        XCTAssertEqual(title([kAXTitleAttribute: "MEM", kAXValueAttribute: "48%"]), "MEM 48%")
        XCTAssertEqual(title([kAXValueAttribute: "23%", kAXHelpAttribute: "电池电量 23%"]), "电池电量 23%")
        XCTAssertEqual(title([kAXHelpAttribute: "Private message", kAXValueAttribute: "47%"]), "App")
        XCTAssertEqual(title([kAXTitleAttribute: "App", kAXValueAttribute: "Private 10%"]), "App")
        XCTAssertEqual(ShelfStatusText.metricLines("47%\nMEM"), ["47% MEM"])
        XCTAssertTrue(ShelfStatusText.metricLines("50%\nApp").isEmpty)
    }

    func testHostOnlyRowSurvivesItsOwnHideButNotRelaunchOrExit() {
        var host = item("app")
        host.hostedOnly = true
        let empty = MenuSnapshot(items: [])
        XCTAssertEqual(empty.retainingHosted([host, item("ordinary")]) { _ in true }, [host])
        XCTAssertTrue(empty.retainingHosted([host]) { _ in false }.isEmpty)
        let new = item("app", pid: 123)
        XCTAssertEqual(MenuSnapshot(items: [new]).retainingHosted([host]) { _ in true }, [new])
    }

    func testDuplicateBundleProcessesHaveDistinctItemIDs() {
        let first = MenuDiscovery.itemID(bundle: "a", pid: 10, index: 0, multipleProcesses: true)
        let second = MenuDiscovery.itemID(bundle: "a", pid: 11, index: 0, multipleProcesses: true)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(MenuDiscovery.itemID(bundle: "a", pid: 10, index: 0, multipleProcesses: false), "a#0")
    }

    func testDisplayFallbackRetriesOnlyRejectedItemsAndKeepsValidFirstCrop() async throws {
        let a = item("first"), b = item("second")
        let left = CGRect(x: -800, y: 0, width: 800, height: 600)
        let right = CGRect(x: 0, y: 0, width: 800, height: 600)
        let bitmap = try XCTUnwrap(NativeIconQuality.bitmap(XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png())?.cgImage)))
        var calls: [[String]] = []
        let batch = try await NativeIconCapture.acrossDisplays([a, b], displays: [left, right, .zero]) { items, display in
            calls.append(items.map(\.id))
            if display == left { return NativeIconBatch(icons: [a.id: bitmap]) }
            return NativeIconBatch(icons: [b.id: bitmap])
        }
        XCTAssertEqual(calls, [[a.id, b.id], [b.id]])
        XCTAssertEqual(Set(batch.icons.keys), [a.id, b.id])
        XCTAssertNil(batch.failure)
        let recovered = try await NativeIconCapture.acrossDisplays([a], displays: [left, right]) { _, display in
            if display == left { return NativeIconBatch(failure: "dimmed") }
            return NativeIconBatch(icons: [a.id: bitmap])
        }
        XCTAssertNotNil(recovered.icons[a.id])
        XCTAssertNil(recovered.failure)
    }

    func testDeniedRecordingNeverRetriesOnAnotherDisplay() async throws {
        var calls = 0
        do {
            _ = try await NativeIconCapture.acrossDisplays([item("test")], displays: [.zero, .infinite]) { _, _ in
                calls += 1
                throw NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
            }
            XCTFail("A denial must stop the whole batch")
        } catch { XCTAssertTrue(ScreenCaptureAccess.isPermissionDenied(error)) }
        XCTAssertEqual(calls, 1)
    }

    func testLiveRevealIsOptInAndRevokedOnCloseDenialAndCategoryChange() async throws {
        try await withModel { model, defaults in
            let favorite = item("favorite"), normal = item("normal"), secret = item("secret")
            model.hideRequested = true
            model.items = [favorite, normal, secret]
            model.policy = ShelfPolicy(assignments: ["favorite": .automatic, "normal": .automatic, "secret": .always])
            model.shelfVisible = { true }
            model.setLiveReveal(true, for: secret)
            model.setLiveReveal(true, for: item("favorite", pid: 122))
            XCTAssertTrue(model.liveRevealBundles.isEmpty)
            model.setLiveReveal(true, for: favorite)
            XCTAssertTrue(model.shelfLiveIcons)
            XCTAssertEqual(defaults.stringArray(forKey: "liveRevealBundles"), ["favorite"])
            XCTAssertTrue(model.liveRevealTargets.isEmpty, "No temporary exposure before recording is authorized")
            model.setLiveSessionAuthorized(true)
            XCTAssertEqual(model.liveRevealTargets, ["favorite"])
            model.shelfVisible = { false }
            model.endShelfSession()
            XCTAssertTrue(model.liveRevealTargets.isEmpty)
            model.shelfVisible = { true }
            model.shelfLivePermissionDenied = true
            XCTAssertTrue(model.liveRevealTargets.isEmpty)
            model.shelfLivePermissionDenied = false
            model.setCategory("favorite", .always)
            XCTAssertTrue(model.liveRevealTargets.isEmpty)
            XCTAssertTrue(model.liveRevealBundles.isEmpty)
            XCTAssertEqual(defaults.stringArray(forKey: "liveRevealBundles"), [])
        }
    }

    func testLiveRevealWaitsForFirstDiscoveryAndClearsOnStop() async throws {
        try await withModel { model, _ in
            let candidate = item("test")
            model.hideRequested = true
            model.items = [candidate]
            model.policy = ShelfPolicy(assignments: [candidate.bundle: .automatic])
            model.setLiveReveal(true, for: candidate)
            model.items = []
            model.shelfVisible = { true }
            var prepared = 0
            let sampled = expectation(description: "A newly discovered item joins the open session")
            let service = ShelfLiveIcons(prepareAccess: { prepared += 1 }, sample: { _, _ in
                XCTAssertEqual(model.liveRevealTargets, [candidate.bundle])
                sampled.fulfill()
                return NativeIconBatch()
            })
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(prepared, 0)
            model.items = [candidate]
            await fulfillment(of: [sampled], timeout: 1)
            XCTAssertEqual(prepared, 1)
            service.stop(model: model)
            XCTAssertTrue(model.liveRevealTargets.isEmpty)
        }
    }
}
