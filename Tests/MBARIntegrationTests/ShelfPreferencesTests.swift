import XCTest
import AppKit
import MBARCore
@testable import MBAR

final class ShelfPreferencesTests: XCTestCase {
    @MainActor func testPerAppOverridesSurvivePresetChangesAndRestoreWithoutReplacingArtwork() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let item = MenuItem(id: "fixture", bundle: "test.single", name: "Fixture", title: "",
                            pid: getpid(), element: AXUIElementCreateApplication(getpid()), frame: nil)
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        let original = NSImage(size: CGSize(width: 24, height: 24))
        model.previews[item.id] = original
        model.shelfIconScale = 0.95
        model.shelfSpacing = .roomy
        var layouts = 0
        model.onShelfContentChanged = { layouts += 1 }
        var style = ShelfItemStyle(mode: .custom, tint: .indigo, opacity: 0.64)
        model.setItemStyle(style, for: item.bundle)
        XCTAssertEqual(layouts, 0)
        style.scale = 1.5
        model.setItemStyle(style, for: item.bundle)
        model.setItemStyle(style, for: item.bundle)
        XCTAssertEqual(layouts, 1)
        XCTAssertEqual(model.shelfGlyphSize(for: item), CGSize(width: 36, height: 36))
        XCTAssertEqual(model.previewWidth(for: item), 40)
        model.selectShelfPreset("linen")
        let local = model.itemStyle(item.bundle).resolving(model.shelfAppearance)
        XCTAssertEqual(local.iconTint, .indigo)
        XCTAssertEqual(local.iconOpacity, 0.64)
        XCTAssertTrue(local.monochrome)
        XCTAssertTrue(model.shelfImage(for: item) === original)
        XCTAssertTrue(model.itemStyle("test.another").isInherited)
        let reopened = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        XCTAssertEqual(reopened.itemStyle(item.bundle), style)
        XCTAssertEqual(reopened.shelfSpacing, .roomy)
        reopened.setItemStyle(.init(), for: item.bundle)
        XCTAssertEqual(reopened.iconScale(for: item), 0.95)
        XCTAssertTrue(reopened.itemStyle(item.bundle).isInherited)
        XCTAssertEqual(reopened.itemStyle(item.bundle).resolving(reopened.shelfAppearance), reopened.shelfAppearance)
    }

    @MainActor func testContinuousEditsUpdateImmediatelyAndFlushOnlyTheLastValue() throws {
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        var changes = 0
        model.onShelfAppearanceChanged = { changes += 1 }
        for percent in 1...50 {
            var appearance = model.shelfAppearance
            appearance.intensity = Double(percent) / 100
            model.setShelfAppearance(appearance, continuous: true)
            XCTAssertEqual(model.shelfAppearance, appearance)
        }
        XCTAssertEqual(changes, 50)
        XCTAssertNil(defaults.data(forKey: "shelfAppearancePreferences"))
        model.flushAppearanceChanges()
        let data = try XCTUnwrap(defaults.data(forKey: "shelfAppearancePreferences"))
        let saved = try JSONDecoder().decode(ShelfAppearancePreferences.self, from: data)
        XCTAssertEqual(saved.appearance.intensity, 0.5)
        XCTAssertEqual(saved.appearance, model.shelfAppearance)
    }

    @MainActor func testAppearanceChangesPersistAcrossLaunchesAndNotifyOpenShelf() throws {
        let suite = "MBARShelfPreferences-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        defaults.set(["example.app"], forKey: "selectedBundles")
        defaults.set(false, forKey: "showShelfLockButton")
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        XCTAssertEqual(model.shelfStyle, .strip)
        XCTAssertEqual(model.shelfToolsSide, .right)
        XCTAssertEqual(model.shelfIconScale, 1)
        XCTAssertEqual(model.shelfPlacement, .anchor)
        XCTAssertEqual(model.shelfAlignment, .left)
        XCTAssertEqual(model.menuRehideDelay.rawValue, 0.3)
        XCTAssertFalse(model.shelfLiveIcons)
        XCTAssertFalse(model.shelfLock.showsButton)
        XCTAssertEqual(model.policy.category("example.app"), .automatic)

        var layouts = 0
        var liveChanges = 0
        model.onShelfContentChanged = { layouts += 1 }
        model.onShelfLiveIconsChanged = { liveChanges += 1 }
        model.shelfStyle = .grid
        model.shelfAlignment = .center
        model.shelfAlignment = .center
        model.shelfPlacement = .right
        model.shelfLiveIcons = true
        model.shelfLiveIcons = true
        model.shelfToolsSide = .left
        model.menuRehideDelay = .threeSeconds
        model.shelfIconScale = 3
        model.shelfIconScale = 1.5
        XCTAssertEqual(layouts, 5)
        XCTAssertEqual(liveChanges, 1)

        let restored = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        XCTAssertEqual(restored.shelfStyle, .grid)
        XCTAssertEqual(restored.shelfToolsSide, .left)
        XCTAssertEqual(restored.menuRehideDelay.rawValue, 3)
        XCTAssertEqual(restored.shelfIconScale, 1.5)
        restored.shelfIconScale = -1
        XCTAssertEqual(restored.shelfIconScale, 0.7)
        restored.shelfIconScale = 1.224
        XCTAssertEqual(restored.shelfIconScale, 1.2)
        XCTAssertEqual(restored.shelfPlacement, .right)
        restored.shelfPlacement = .anchor
        XCTAssertEqual(restored.shelfAlignment, .center)
        XCTAssertTrue(restored.shelfLiveIcons)
        XCTAssertEqual(restored.policy.category("example.app"), .automatic)
        defaults.set("invalid", forKey: "shelfIconScale")
        defaults.set("unknown", forKey: "shelfToolsSide")
        defaults.set("unknown", forKey: "shelfStyle")
        defaults.set("unknown", forKey: "shelfPlacement")
        defaults.set("unknown", forKey: "shelfAlignment")
        defaults.set(99, forKey: "menuRehideDelay")
        let fallback = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        XCTAssertEqual(fallback.shelfStyle, .strip)
        XCTAssertEqual(fallback.shelfToolsSide, .right)
        XCTAssertEqual(fallback.shelfIconScale, 1)
        XCTAssertEqual(fallback.shelfPlacement, .anchor)
        XCTAssertEqual(fallback.shelfAlignment, .left)
        XCTAssertEqual(fallback.menuRehideDelay.rawValue, 0.3)
    }
}
