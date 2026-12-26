#if DEBUG
import AppKit
import ApplicationServices
import MBARCore
import SwiftUI

/// Isolated UI fixtures: no system hiding, live menu discovery, or production icon store.
@MainActor enum SettingsPreview {
    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MBAR-SettingsPreview-" + UUID().uuidString)
        let runtime = HidingRuntime(available: { true }, create: { _, completion in
            completion(nil)
            return NSObject()
        }, release: { _ in })
        let defaults = UserDefaults(suiteName: directory.lastPathComponent)!
        defer { defaults.removePersistentDomain(forName: directory.lastPathComponent) }
        let model = AppModel(hiding: HidingService(runtime: runtime), iconLibrary: IconLibrary(directory: directory),
                             defaults: defaults, isAccessibilityTrusted: { true })
        let identifier = Bundle.main.bundleIdentifier ?? ""
        let noPermission = identifier.hasSuffix(".Permission")
        let activeWithoutSelection = identifier.hasSuffix(".ActiveEmpty")
        func option(_ prefix: String) -> String? {
            CommandLine.arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        }
        let previewStyle = option("--shelf-preview=").flatMap(ShelfStyle.init(rawValue:))
        let showShelf = identifier.hasSuffix(".Shelf") || previewStyle != nil
        if let pane = option("--settings-pane=").flatMap(SettingsPane.init(rawValue:)) { model.settingsPane = pane }
        if let preset = option("--appearance-preset=") { model.selectShelfPreset(preset) }
        model.trusted = !noPermission
        model.hideRequested = activeWithoutSelection
        model.policy = activeWithoutSelection ? ShelfPolicy() : ShelfPolicy(assignments: [
            "preview.focus": .automatic, "preview.sync": .always, "preview.music": .automatic
        ])
        let examples = [("preview.focus", L("fixtures.focus")), ("preview.sync", L("fixtures.fileSync")),
                        ("preview.music", L("fixtures.music")), ("preview.calendar", L("fixtures.calendar")),
                        ("preview.weather", L("fixtures.weather")), ("preview.notes", L("fixtures.notes"))]
        if !noPermission {
            model.items = examples.map { bundle, name in
                MenuItem(id: bundle + "#0", bundle: bundle, name: name, title: name,
                         pid: 0, element: AXUIElementCreateApplication(getpid()), frame: nil)
            }
            model.items.append(MenuItem(id: "preview.sync#1", bundle: "preview.sync", name: L("fixtures.fileSync"), title: L("fixtures.fileSync"),
                                        pid: 0, element: AXUIElementCreateApplication(getpid()), frame: nil))
        } else {
            model.error = L("model.allowAccessibilityToFindAndOpen")
        }
        if showShelf {
            model.shelfStyle = previewStyle ?? .strip
            if let side = option("--shelf-tools=").flatMap(ShelfToolsSide.init(rawValue:)) { model.shelfToolsSide = side }
            if let scale = option("--shelf-scale=").flatMap(Double.init) { model.shelfIconScale = scale }
            let symbols = ["moon.stars.fill", "arrow.triangle.2.circlepath", "music.note", "calendar", "cloud.sun", "note.text"]
            model.items = Array(model.items.prefix(examples.count))
            model.policy = ShelfPolicy(assignments: Dictionary(uniqueKeysWithValues: examples.map { ($0.0, .automatic) }))
            for (item, symbol) in zip(model.items, symbols) {
                model.previews[item.id] = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            }
        }
        let size = showShelf ? ShelfMetrics.size(style: model.shelfStyle, itemWidths: model.collected.map(model.previewWidth),
                                                  available: CGSize(width: 550, height: 400), showsLock: model.shelfLock.showsButton,
                                                  scale: model.shelfIconScale, tallestGlyphHeight: model.shelfMaxGlyphHeight)
                             : CGSize(width: 620, height: 660)
        let window = showShelf
            ? NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            : SettingsWindow(model: model)
        window.isReleasedWhenClosed = false
        if identifier.hasSuffix(".Dark") { window.appearance = NSAppearance(named: .darkAqua) }
        if showShelf {
            window.title = L("fixtures.mbarShelfDevelopmentPreview")
            window.backgroundColor = .clear
            window.isOpaque = false
            let host = ShelfHostingView(rootView: ShelfView(model: model, width: size.width, height: size.height))
            window.contentView = ShelfBackdrop(frame: NSRect(origin: .zero, size: size),
                                               configuration: model.shelfAppearance, content: host)
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        if showShelf, let host = (window.contentView as? ShelfBackdrop)?.content {
            window.recalculateKeyViewLoop()
            window.makeFirstResponder(host)
        }
        app.activate(ignoringOtherApps: true)
        withExtendedLifetime((window, model)) { app.run() }
    }
}
#endif
