import AppKit
import Combine
import MBARCore
import XCTest
@testable import MBAR

final class ShelfWorkTests: XCTestCase {
    func testStatusTitleSkipsUnusedCrossProcessQueriesAndKeepsFallbackOrder() {
        for (values, expected, count) in [
            ([kAXTitleAttribute: "CPU 7%"], "CPU 7%", 1),
            ([kAXTitleAttribute: "", kAXDescriptionAttribute: "App"], "App", 2),
            ([kAXIdentifierAttribute: "Identifier"], "Identifier", 3),
            ([:], "Fallback", 3)
        ] {
            var reads = [String]()
            let text = MenuDiscovery.statusTitle(fallback: "Fallback") { name in
                reads.append(name)
                return values[name]
            }
            XCTAssertEqual(text, expected)
            XCTAssertEqual(reads, Array([kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute].prefix(count)))
        }
    }

    @MainActor func testIdenticalScansDoNotRepublishItemsButNewTitlesAndPermissionChangesDo() throws {
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        var trusted = true
        var complete: ((MenuSnapshot) -> Void)?
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults,
                             isAccessibilityTrusted: { trusted }, scanMenuItems: { complete = $0 })
        let element = AXUIElementCreateApplication(getpid())
        func scan(_ title: String) -> MenuSnapshot {
            MenuSnapshot(items: [.init(id: id, bundle: "test.item", name: "Status", title: title, pid: -1,
                                      element: element, frame: nil)])
        }
        model.policy = ShelfPolicy(assignments: ["test.item": .automatic])
        model.shelfVisible = { true }
        var publications = 0, layouts = 0, callbacks = 0
        let subscription = model.$items.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        model.onShelfContentChanged = { layouts += 1 }
        for title in ["CPU 2%", "CPU 2%", "CPU 3%"] {
            model.refresh { callbacks += 1 }
            try XCTUnwrap(complete)(scan(title))
        }
        XCTAssertEqual(callbacks, 3)
        XCTAssertEqual(publications, 2)
        XCTAssertEqual(layouts, 2)
        model.refresh { callbacks += 1 }
        let late = try XCTUnwrap(complete)
        trusted = false
        model.checkPermissions()
        late(scan("old"))
        XCTAssertEqual(callbacks, 4)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.refreshing)
        XCTAssertFalse(model.trusted)
    }
    @MainActor private func withModel(count: Int, _ verify: (AppModel) throws -> Void) throws {
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults,
                             isAccessibilityTrusted: { true }, scanMenuItems: { _ in })
        model.items = (0..<count).map { index in
            let bundle = "fixture.\(index)"
            return MenuItem(id: "\(index)", bundle: bundle, name: "应用 \((index * 13) % count)", title: "",
                            pid: getpid(), element: AXUIElementCreateApplication(getpid()), frame: nil)
        }
        model.policy = ShelfPolicy(assignments: Dictionary(uniqueKeysWithValues: model.items.map { ($0.bundle, .automatic) }))
        try verify(model)
    }

    @MainActor func testChangingCategoryOrderAndIdentityInvalidatesDisplayedRows() throws {
        try withModel(count: 4) { model in
            let initial = model.collected
            XCTAssertEqual(initial.count, 4)
            XCTAssertEqual(model.groups.count, 4)
            model.policy.assignments[initial[1].bundle] = .always
            let remaining = initial.filter { $0.id != initial[1].id }
            XCTAssertEqual(model.collected.map(\.id), remaining.map(\.id))
            model.setShelfOrder(.custom, ids: remaining.reversed().map(\.id))
            XCTAssertEqual(model.collected.map(\.id), remaining.reversed().map(\.id))
            model.setShelfOrder(.custom, ids: remaining.map(\.id))
            XCTAssertEqual(model.collected.map(\.id), remaining.map(\.id))

            let item = remaining[0]
            let replaced = MenuItem(id: item.id, bundle: item.bundle, name: "B", title: "new", pid: getpid() + 1,
                                    element: AXUIElementCreateApplication(getpid() + 1), frame: nil)
            model.items = [replaced, initial[1]]
            XCTAssertEqual(model.collected.map(\.pid), [replaced.pid])
            XCTAssertEqual(model.groups.count, 2)
            model.items.removeAll()
            XCTAssertTrue(model.groups.isEmpty)
            XCTAssertTrue(model.collected.isEmpty)
        }
    }

    /// Only the model reads used by Settings and the shelf. No AX calls, system icons or live capture.
    @MainActor func testRepeatedModelReadsBenchmark() throws {
        guard ProcessInfo.processInfo.environment["MBAR_BENCH_READS"] == "1" else { return }
        for count in [10, 40] {
            try withModel(count: count) { model in
                var checksum = 0
                @MainActor func read() {
                    checksum += model.groups.count
                    checksum += model.collected.count
                    checksum += Int(model.shelfMaxGlyphHeight)
                }
                for _ in 0..<10 { read() }
                var batches = [Double]()
                for _ in 0..<5 {
                    let start = clock()
                    for _ in 0..<200 { read() }
                    let seconds = Double(clock() - start) / Double(CLOCKS_PER_SEC)
                    batches.append(seconds * 1000)
                }
                XCTAssertEqual(checksum, 1010 * (count * 2 + 18))
                print("SHELF_READS items=\(count) reads=200 cpu_ms=\(batches.sorted()[2]) samples=\(batches)")
            }
        }
    }
}
