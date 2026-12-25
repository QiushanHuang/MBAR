import AppKit
import Combine
import SwiftUI

enum SettingsPane: String, CaseIterable {
    case apps, shelf, appearance

    var title: String {
        switch self {
        case .apps: return "菜单栏应用"
        case .shelf: return "下拉栏"
        case .appearance: return "外观"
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
        selection = model.$settingsPane.removeDuplicates().sink { [weak self] pane in
            self?.title = pane.title
            self?.toolbar?.selectedItemIdentifier = pane.identifier
        }
        attachSettings()
        center()
    }

    func attachSettings() {
        if !(contentView is NSHostingView<SettingsView>) {
            contentView = NSHostingView(rootView: SettingsView(model: model))
        }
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
        guard let index = SettingsPane.allCases.firstIndex(where: { $0.identifier == id }) else { return nil }
        let page = SettingsPane.allCases[index]
        let item = NSToolbarItem(itemIdentifier: id)
        item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
        item.label = page.title
        item.toolTip = "\(page.title)  ⌘\(index + 1)"
        item.target = self
        item.action = #selector(selectPane(_:))
        return item
    }
    @objc private func selectPane(_ item: NSToolbarItem) {
        if let page = SettingsPane.allCases.first(where: { $0.identifier == item.itemIdentifier }) {
            model.settingsPane = page
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if attachedSheet == nil, event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
           let digit = Int(event.charactersIgnoringModifiers ?? ""), (1...SettingsPane.allCases.count).contains(digit) {
            model.settingsPane = SettingsPane.allCases[digit - 1]
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
