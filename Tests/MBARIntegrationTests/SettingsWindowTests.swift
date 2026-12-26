import AppKit
import MBARCore
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MBAR

final class SettingsWindowTests: XCTestCase {
    @MainActor private func withWindow(_ check: (AppModel, SettingsWindow) async throws -> Void) async throws {
        _ = NSApplication.shared
        let id = "MBAR.SettingsTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        let runtime = HidingRuntime(available: { true }, create: { _, _ in XCTFail("Preview attempted hiding"); return nil },
                                    release: { _ in })
        let model = AppModel(hiding: HidingService(runtime: runtime), iconLibrary: IconLibrary(directory: directory),
                             defaults: defaults, isAccessibilityTrusted: { true },
                             scanMenuItems: { _ in XCTFail("Preview requested a system scan") })
        let examples = [("calendar", "日历"), ("coffee", "咖啡杯"), ("music", "音乐"), ("screen", "屏幕管理"),
                        ("sync", "文件同步"), ("weather", "天气"), ("focus", "专注模式"), ("long", "应用标题很长时应当只占一行并且不挤占右侧操作的位置")]
        model.items = examples.map { bundle, name in
            MenuItem(id: bundle, bundle: "test." + bundle, name: name, title: name, pid: -1,
                     element: AXUIElementCreateApplication(getpid()), frame: nil)
        }
        model.policy = ShelfPolicy(assignments: ["test.focus": .automatic, "test.music": .automatic,
                                                   "test.coffee": .automatic, "test.sync": .always])
        let window = SettingsWindow(model: model)
        defer {
            window.orderOut(nil)
            model.iconLibrary.shutdown()
        }
        try await check(model, window)
    }

    @MainActor func testToolbarShortcutsAndReopeningKeepCurrentPaneAndRetireHiddenPreview() async throws {
        try await withWindow { model, window in
            window.setFrameOrigin(CGPoint(x: -4000, y: -4000))
            window.orderFrontRegardless()
            XCTAssertEqual(window.toolbar?.items.map(\.itemIdentifier), SettingsPane.allCases.map(\.identifier))
            for (index, pane) in SettingsPane.allCases.enumerated() {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: String(index + 1),
                    charactersIgnoringModifiers: String(index + 1), isARepeat: false, keyCode: 0))
                XCTAssertTrue(window.performKeyEquivalent(with: event))
                XCTAssertEqual(model.settingsPane, pane)
                XCTAssertEqual(window.toolbar?.selectedItemIdentifier, pane.identifier)
                XCTAssertEqual(window.title, pane.title)
                let item = try XCTUnwrap(window.toolbar?.items[index])
                XCTAssertNotNil(item.image)
            }
            model.shelfEditor.section = .foreground
            model.shelfEditor.previewBackground = .split
            model.selectShelfPreset("quiet-glass")
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(120))
            if #available(macOS 26, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                XCTAssertFalse(window.childWindows?.isEmpty ?? true)
            }
            window.hideForShelf()
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertFalse(window.contentView is NSHostingView<SettingsView>)
            XCTAssertTrue(window.childWindows?.isEmpty ?? true)
            window.attachSettings()
            XCTAssertTrue(window.contentView is NSHostingView<SettingsView>)
            XCTAssertEqual(model.settingsPane, .appearance)
            XCTAssertEqual(model.shelfEditor.section, .foreground)
            XCTAssertEqual(model.shelfEditor.previewBackground, .split)
        }
    }

    @MainActor func testOpeningAndSwitchingWithPointerDoesNotLeaveStaleToolbarFocus() async throws {
        try await withWindow { model, window in
            window.setFrameOrigin(.init(x: -4000, y: -4000))
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertTrue(window.firstResponder === window)
            window.selectNextKeyView(nil)
            XCTAssertTrue(window.firstResponder is NSView, "Tab should still enter the key loop")
            let content = try XCTUnwrap(window.contentView)
            for _ in 0..<40 {
                window.selectPreviousKeyView(nil)
                if let view = window.firstResponder as? NSView, !view.isDescendant(of: content) { break }
            }
            let focus = try XCTUnwrap(window.firstResponder as? NSView)
            XCTAssertFalse(focus.isDescendant(of: content))
            let next = try XCTUnwrap(window.toolbar?.items[1])
            XCTAssertTrue(NSApp.sendAction(next.action!, to: next.target, from: next))
            XCTAssertEqual(model.settingsPane, .shelf)
            XCTAssertFalse(window.firstResponder === focus)
            window.hideForShelf()
            window.attachSettings()
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertTrue(window.firstResponder === window)
            XCTAssertEqual(window.toolbar?.selectedItemIdentifier, SettingsPane.shelf.identifier)
        }
    }

    @MainActor func testIconSheetOpensWithoutAButtonRingAndTabCanStillEnter() async throws {
        try await withWindow { model, window in
            window.setFrameOrigin(.init(x: -4000, y: -4000))
            window.makeKeyAndOrderFront(nil)
            model.iconSettingsBundle = "test.sync"
            defer { model.iconSettingsBundle = nil }
            for _ in 0..<25 where window.attachedSheet == nil {
                try await Task.sleep(for: .milliseconds(40))
            }
            let sheet = try XCTUnwrap(window.attachedSheet)
            try await Task.sleep(for: .milliseconds(350))
            XCTAssertTrue(sheet.firstResponder === sheet, "Opening the icon sheet should leave buttons unfocused")
            XCTAssertFalse(sheet.preventsApplicationTerminationWhenModal,
                           "A clean icon sheet must allow the system's Quit & Reopen request")
            sheet.selectNextKeyView(nil)
            XCTAssertTrue(sheet.firstResponder is NSView, "Keyboard navigation remains available on demand")
        }
    }

    @MainActor func testSearchAndVisibilityFilterComposeWithoutChangingAssignments() async throws {
        try await withWindow { model, _ in
            let original = model.policy
            @MainActor func matches(_ query: String, _ category: ItemCategory?) -> [String] {
                let filter = AppListFilter(query: query, category: category)
                return model.items.filter { filter.matches($0, policy: original) }.map(\.id)
            }
            XCTAssertEqual(matches("   专注  ", .automatic), ["focus"])
            XCTAssertEqual(matches("Test.FOCUS", nil), ["focus"])
            XCTAssertTrue(matches("focus", .visible).isEmpty)
            XCTAssertEqual(matches("", .always), ["sync"])
            XCTAssertEqual(matches("   ", nil).count, 8)
            XCTAssertEqual(original, model.policy)
        }
    }

    /// Opt-in local screenshots include only the test window and its own
    /// optical children. No live menu-bar images or desktop pixels.
    @MainActor func testSettingsScreenshots() async throws {
        guard #available(macOS 14.4, *), let path = ProcessInfo.processInfo.environment["MBAR_SNAPSHOT_DIRECTORY"] else {
            throw XCTSkip("Set MBAR_SNAPSHOT_DIRECTORY for visual review of synthetic settings.")
        }
        let output = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try await withWindow { model, window in
            let previous = NSWorkspace.shared.frontmostApplication
            let oldPolicy = NSApp.activationPolicy()
            NSApp.setActivationPolicy(.accessory)
            defer {
                NSApp.setActivationPolicy(oldPolicy)
                if NSApp.isActive, let previous, previous.processIdentifier != getpid() { previous.activate() }
            }
            NSApp.activate(ignoringOtherApps: true)
            window.appearance = NSAppearance(named: .aqua)
            window.center()
            window.makeKeyAndOrderFront(nil)
            @MainActor func snapshot(_ name: String) async throws {
                window.contentView?.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(420))
                let screen = try XCTUnwrap(window.screen)
                let number = try XCTUnwrap(screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)
                let available = try await SCShareableContent.currentProcess
                let display = try XCTUnwrap(available.displays.first { $0.displayID == number.uint32Value })
                let ids = ([window as NSWindow] + (window.childWindows ?? [])).map(\.windowNumber)
                let targets = available.windows.filter { ids.contains(Int($0.windowID)) }
                XCTAssertTrue(targets.contains { Int($0.windowID) == window.windowNumber })
                let filter = SCContentFilter(display: display, including: targets)
                let config = SCStreamConfiguration()
                let frame = window.frame
                config.sourceRect = NSRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                                           width: frame.width, height: frame.height)
                config.width = Int(frame.width)
                config.height = Int(frame.height)
                config.includeChildWindows = false
                config.ignoreShadowsDisplay = true
                config.showsCursor = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                let bitmap = NSBitmapImageRep(cgImage: image)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: output.appendingPathComponent(name + ".png"), options: .atomic)
                print("[QA] \(name) frame=\(frame.size) content=\(window.contentView?.bounds.size ?? .zero) children=\(targets.count - 1) key=\(window.isKeyWindow)")
            }
            try await snapshot("apps")
            model.settingsPane = .shelf
            try await snapshot("layout")
            model.settingsPane = .appearance
            model.shelfToolsSide = .left
            model.shelfIconScale = 0.95
            model.selectShelfPreset("quiet-glass")
            try await snapshot("quiet")
            model.shelfEditor.previewBackground = .split
            model.shelfEditor.section = .foreground
            try await snapshot("split")
            model.shelfEditor.previewBackground = .light
            try await snapshot("light")
            model.shelfEditor.previewBackground = .dark
            try await snapshot("dark")
            model.selectShelfPreset("midnight")
            try await snapshot("foreground")
            model.shelfEditor.section = .background
            window.appearance = NSAppearance(named: .darkAqua)
            model.shelfEditor.previewBackground = .desktop
            try await snapshot("gradient")
            model.selectShelfPreset("dusk")
            model.shelfEditor.section = .edges
            try await snapshot("edges")
            model.shelfEditor.section = .background
            window.setContentSize(window.contentMinSize)
            try await snapshot("compact")
            model.settingsPane = .apps
            model.items = []
            model.trusted = false
            try await snapshot("access")
            let sample = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)
            let style = ShelfItemStyle(mode: .custom, tint: .sea, opacity: 0.94, scale: 1.4)
            let editor = ShelfItemStyleEditor(name: "咖啡杯", image: sample, appearance: model.shelfAppearance,
                                              globalScale: 1, preserveOriginal: false, draft: style,
                                              cancel: {}, save: { _ in })
            window.contentView = NSHostingView(rootView: editor)
            try await snapshot("item")
        }
    }
}
