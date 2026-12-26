import MBARCore
import AppKit
import Combine
import SwiftUI

enum SettingsPane: String, CaseIterable {
    case apps, shelf, appearance

    var title: String {
        switch self {
        case .apps: return L("pane.apps")
        case .shelf: return L("pane.shelf")
        case .appearance: return L("pane.appearance")
        }
    }
    var symbol: String {
        switch self {
        case .apps: return "menubar.rectangle"
        case .shelf: return "rectangle.grid.1x2"
        case .appearance: return "paintpalette"
        }
    }
    var identifier: NSToolbarItem.Identifier { .init("MBAR.Settings." + rawValue) }
}

/// Use AppKit's preferences toolbar so page selection, keyboard focus and the
/// window title stay in sync, including opens from the status-item menu.
@MainActor final class SettingsWindow: NSWindow, NSToolbarDelegate, NSWindowDelegate {
    private let model: AppModel
    private var selection: AnyCancellable?

    init(model: AppModel) {
        self.model = model
        super.init(contentRect: CGRect(x: 0, y: 0, width: 636, height: 546),
                   styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        contentMinSize = CGSize(width: 580, height: 452)
        delegate = self
        let bar = NSToolbar(identifier: "MBAR.Settings")
        bar.delegate = self
        bar.allowsUserCustomization = false
        bar.displayMode = .iconAndLabel
        toolbarStyle = .preference
        toolbar = bar
        selection = model.$settingsPane.combineLatest(model.$language).sink { [weak self] pane, _ in
            guard let self else { return }
            self.title = pane.title
            self.toolbar?.selectedItemIdentifier = pane.identifier
            for item in self.toolbar?.items ?? [] {
                self.updateLabel(item)
            }
        }
        attachSettings()
        center()
    }

    func attachSettings() {
        if !(contentView is NSHostingView<SettingsView>) {
            contentView = NSHostingView(rootView: SettingsView(model: model))
        }
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        let opening = !isVisible
        super.makeKeyAndOrderFront(sender)
        // The pane selection already identifies the current page. Leave the
        // key loop intact, but wait for Tab before highlighting a control.
        if opening && attachedSheet == nil { makeFirstResponder(nil) }
    }

    // SwiftUI sheets have their own key loop. Opening the icon picker
    // should not draw a ring around its first button before the first Tab.
    func windowWillBeginSheet(_ notification: Notification) {
        guard model.iconSettingsBundle != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let sheet = self.attachedSheet, self.model.iconSettingsBundle != nil,
                  sheet.attachedSheet == nil, !(sheet.firstResponder is NSTextView) else { return }
            sheet.makeFirstResponder(nil)
        }
    }

    private func releaseToolbarFocus() {
        // Toolbar controls sit in the window frame, outside the hosting view.
        // Don't disturb a field editor or keyboard focus inside the page.
        guard attachedSheet == nil, let contentView, let view = firstResponder as? NSView,
              view.window === self, !(view is NSTextView), !view.isDescendant(of: contentView) else { return }
        makeFirstResponder(nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            releaseToolbarFocus()
        }
        super.sendEvent(event)
    }

    func hideForShelf() {
        guard attachedSheet == nil else { return }
        orderOut(nil)
        detachSettings()
    }

    func windowWillClose(_ notification: Notification) { detachSettings() }

    private func detachSettings() {
        model.flushAppearanceChanges()
        // A retained window shouldn't keep a second live glass preview and
        // a hidden list subscribed to every status update.
        contentView = NSView(frame: contentView?.frame ?? .zero)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPane.allCases.map(\.identifier)
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard SettingsPane.allCases.contains(where: { $0.identifier == id }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        updateLabel(item)
        item.target = self
        item.action = #selector(selectPane(_:))
        return item
    }
    private func updateLabel(_ item: NSToolbarItem) {
        guard let index = SettingsPane.allCases.firstIndex(where: { $0.identifier == item.itemIdentifier }) else { return }
        let page = SettingsPane.allCases[index]
        guard item.label != page.title else { return }
        item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
        item.label = page.title
        item.toolTip = "\(page.title)  ⌘\(index + 1)"
    }
    @objc private func selectPane(_ item: NSToolbarItem) {
        if let page = SettingsPane.allCases.first(where: { $0.identifier == item.itemIdentifier }) {
            if NSApp.currentEvent?.type != .keyDown { releaseToolbarFocus() }
            model.settingsPane = page
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if attachedSheet == nil, event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           let digit = Int(event.charactersIgnoringModifiers ?? ""), (1...SettingsPane.allCases.count).contains(digit) {
            releaseToolbarFocus()
            model.settingsPane = SettingsPane.allCases[digit - 1]
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
