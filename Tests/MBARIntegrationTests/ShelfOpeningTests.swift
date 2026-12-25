import AppKit
import MBARCore
import XCTest
@testable import MBAR

final class ShelfOpeningTests: XCTestCase {
    @MainActor func testShelfOpensWithCachedItemsBeforeAnInFlightScanCompletes() throws {
        let suite = "MBAR.ShelfOpeningTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        var finishScan: ((MenuSnapshot) -> Void)?
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults,
                             isAccessibilityTrusted: { true }, scanMenuItems: { finishScan = $0 })
        let cached = item("cached")
        let refreshed = item("refreshed")
        model.items = [cached]
        model.policy = ShelfPolicy(assignments: [cached.bundle: .automatic, refreshed.bundle: .automatic])
        model.refresh()
        let complete = try XCTUnwrap(finishScan)

        var presentations: [[String]] = []
        var visibleContents: [String] = []
        model.shelfVisible = { !presentations.isEmpty }
        model.onShelfContentChanged = { [weak model] in
            guard let model, model.shelfVisible?() == true else { return }
            visibleContents = model.collected.map(\.id)
        }
        model.prepareShelf { presentations.append(model.collected.map(\.id)) }

        XCTAssertEqual(presentations, [[cached.id]])
        XCTAssertTrue(model.refreshing)

        complete(MenuSnapshot(items: [refreshed], error: nil))
        XCTAssertEqual(visibleContents, [refreshed.id])
        XCTAssertEqual(presentations, [[cached.id]])
        XCTAssertFalse(model.refreshing)
    }

    private func item(_ name: String) -> MenuItem {
        MenuItem(id: name, bundle: "local.fixture." + name, name: name, title: name, pid: getpid(),
                 element: AXUIElementCreateApplication(getpid()), frame: nil)
    }
}
