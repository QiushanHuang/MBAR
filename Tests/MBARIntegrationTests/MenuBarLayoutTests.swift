import AppKit
import MBARCore
import XCTest
@testable import MBAR

final class MenuBarLayoutTests: XCTestCase {
    let a = "status:example.A::Item-0"
    let b = "status:example.B::Custom"
    let clock = "module:Clock"

    func testTrailingDistancesOrderUniqueItemsAndRejectAmbiguousSlots() throws {
        let values = [a: 140.0, b: 401.5, clock: 0, "status:example.C::one": 22,
                      "status:example.C::two": 77, "status:example.D::one": 22]
        let layout = try MenuBarLayout(positions: values)
        XCTAssertEqual(layout.orderedBundles, ["example.B", "example.A"])
        let moved = try layout.reordering(["example.A", "example.B"])
        XCTAssertEqual(moved.positions[a], 401.5)
        XCTAssertEqual(moved.positions[b], 140)
        XCTAssertEqual(moved.positions[clock], 0)
        XCTAssertEqual(moved.positions["status:example.C::one"], 22)
        XCTAssertThrowsError(try layout.reordering(["example.C", "example.A"]))
        XCTAssertThrowsError(try layout.reordering(["example.A", "example.A"]))
        XCTAssertThrowsError(try MenuBarLayout(positions: [a: .nan]))
    }

    func testChangingAndRestoringPreferencesInIsolatedDomain() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("fixture.plist")
        let saved = folder.appendingPathComponent("Undo.plist")
        let original = [a: 130.0, b: 264.5, clock: 0]
        let fixture: [String: Any] = ["TrailingItemPreferredPositions": original, "unrelated": ["abc", "def"]]
        try PropertyListSerialization.data(fromPropertyList: fixture, format: .binary, options: 0).write(to: url)
        let service = MenuBarLayoutService(url: url, backup: saved)
        let layout = try MenuBarLayout.read(url)
        let updated = try await service.apply(["example.A", "example.B"], expected: layout)
        XCTAssertEqual(updated.positions[b], 130)
        XCTAssertEqual(try MenuBarLayout.read(url), updated)
        do {
            _ = try await service.apply(["example.B", "example.A"], expected: layout)
            XCTFail("A stale preview must not overwrite newer positions")
        } catch { XCTAssertEqual(error as? LayoutError, .conflict) }
        let intervening = try await MenuBarLayoutService(url: url, backup: folder.appendingPathComponent("other.plist"))
            .apply(["example.B", "example.A"], expected: updated)
        XCTAssertEqual(intervening, layout)
        // Restoring an already restored snapshot is idempotent.
        let unchanged = try await service.restore()
        XCTAssertEqual(unchanged, layout)
        _ = try await service.apply(["example.A", "example.B"], expected: layout)
        let restored = try await MenuBarLayoutService(url: url, backup: saved).restore()
        XCTAssertEqual(restored, layout)
        XCTAssertEqual(try MenuBarLayout.read(url), layout)
        let document = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        XCTAssertEqual(document?["unrelated"] as? [String], ["abc", "def"])
    }

    func testRestoreRejectsIndependentRearrangementOfAffectedSlots() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("fixture.plist")
        let c = "status:example.C::third"
        let original = try MenuBarLayout(positions: [a: 100, b: 200, c: 300])
        try PropertyListEncoder().encode([MenuBarLayout.key: original.positions]).write(to: url)
        let first = MenuBarLayoutService(url: url, backup: dir.appendingPathComponent("A.plist"))
        let second = MenuBarLayoutService(url: url, backup: dir.appendingPathComponent("B.plist"))
        let moved = try await first.apply(["example.A", "example.B"], expected: original)
        let external = try await second.apply(["example.B", "example.C"], expected: moved)
        do {
            _ = try await first.restore()
            XCTFail("Restore must not undo a later system change")
        } catch { XCTAssertEqual(error as? LayoutError, .conflict) }
        XCTAssertEqual(try MenuBarLayout.read(url), external)
    }

    @MainActor func testShelfOrderPersistsAndFollowsNativeChangesWhenOpening() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: dir.lastPathComponent))
        defer {
            defaults.removePersistentDomain(forName: dir.lastPathComponent)
            try? FileManager.default.removeItem(at: dir)
        }
        let url = dir.appendingPathComponent("layout.plist")
        func launch() -> AppModel {
            let model = AppModel(iconLibrary: IconLibrary(directory: dir), defaults: defaults,
                                 isAccessibilityTrusted: { true }, scanMenuItems: { _ in }, layoutURL: url)
            model.items = ["A","B","C"].map { name in
                MenuItem(id: name, bundle: "example." + name, name: name, title: name,
                         pid: getpid(), element: AXUIElementCreateApplication(getpid()), frame: nil)
            }
            model.policy = ShelfPolicy(assignments: Dictionary(uniqueKeysWithValues: model.items.map { ($0.bundle, .automatic) }))
            return model
        }
        func fixture(_ positions: [String: Double]) throws {
            try PropertyListEncoder().encode(["TrailingItemPreferredPositions": positions]).write(to: url, options: .atomic)
        }
        try fixture([a: 130, b: 400])
        let model = launch()
        XCTAssertEqual(model.collected.map(\.id), ["A","B","C"])
        model.setShelfOrder(.system)
        XCTAssertEqual(model.collected.map(\.id), ["B","A","C"])
        try fixture([a: 450, b: 300])
        model.prepareShelf { XCTAssertEqual(model.collected.map(\.id), ["A","B","C"]) }
        model.saveOrderSnapshot(["B","C","A"])
        XCTAssertEqual(launch().savedShelfOrder, ["B","C","A"])
        model.setShelfOrder(.custom, ids: ["C","A","B"])
        XCTAssertEqual(launch().collected.map(\.id), ["C","A","B"])
        model.setShelfOrder(.system)
        try Data("invalid".utf8).write(to: url)
        model.prepareShelf { XCTAssertEqual(model.collected.map(\.id), ["A","B","C"]) }
        XCTAssertNotNil(model.layoutNotice)
    }
}
