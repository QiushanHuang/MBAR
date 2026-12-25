import SwiftUI
import AppKit
import MBARCore

extension ItemCategory {
    var title: String {
        switch self {
        case .visible: return "常驻菜单栏"
        case .automatic: return "收入下拉栏"
        case .always: return "始终隐藏"
        }
    }
}

extension ShelfStyle {
    var title: String {
        switch self {
        case .strip: return "图标条"
        case .grid: return "网格"
        case .list: return "列表"
        }
    }
}

extension ShelfPlacement {
    var title: String {
        switch self {
        case .left: return "屏幕左侧"
        case .anchor: return "入口下方"
        case .right: return "屏幕右侧"
        }
    }
}

extension ShelfAlignment {
    var title: String {
        switch self {
        case .left: return "向左展开"
        case .center: return "居中展开"
        case .right: return "向右展开"
        }
    }
}

struct InfoButton: View {
    let label: String
    let detail: String
    @State private var isPresented = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(detail)
        .accessibilityLabel(label)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            Text(detail).font(.callout).fixedSize(horizontal: false, vertical: true)
                .frame(width: 260, alignment: .leading).padding(16)
        }
    }
}

struct ShelfView: View {
    @ObservedObject var model: AppModel
    let width: CGFloat
    var height: CGFloat = ShelfMetrics.height
    @StateObject private var focus = ShelfFocusCoordinator()

    var body: some View {
        let items = model.collected
        let tallest = model.shelfMaxGlyphHeight
        Group {
            if model.shelfStyle == .strip {
                let itemHeight = ShelfMetrics.stripItemHeight(scale: model.shelfIconScale, tallestGlyphHeight: tallest)
                HStack(spacing: 2) {
                    if toolsOnLeft {
                        tools(itemCount: max(1, items.count), columns: max(1, items.count))
                        Divider().frame(height: 16)
                    }
                    if items.isEmpty {
                        emptyState
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: model.shelfSpacing.points) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    itemControl(item, index: index, columns: items.count)
                                        .frame(width: model.previewWidth(for: item),
                                               height: itemHeight)
                                }
                            }
                        }
                        .frame(height: itemHeight)
                        .clipped()
                        .shelfInkViewport()
                    }
                    if !toolsOnLeft {
                        Divider().frame(height: 16)
                        tools(itemCount: max(1, items.count), columns: max(1, items.count))
                    }
                }
                .padding(.horizontal, ShelfMetrics.stripInset)
            } else {
                let columns = model.shelfStyle == .grid ? ShelfMetrics.gridColumns(for: width, itemCount: items.count, spacing: model.shelfSpacing) : 1
                VStack(spacing: 0) {
                    if items.isEmpty {
                        emptyState
                    } else {
                        let rowHeight = model.shelfStyle == .grid
                            ? ShelfMetrics.tileHeight(scale: model.shelfIconScale, tallestGlyphHeight: tallest)
                            : ShelfMetrics.listRowHeight(scale: model.shelfIconScale, tallestGlyphHeight: tallest)
                        ScrollView(.vertical) {
                            // Keep offscreen buttons registered so keyboard navigation can reach every row.
                            VStack(spacing: model.shelfSpacing.points) {
                                ForEach(0..<((items.count + columns - 1) / columns), id: \.self) { row in
                                    HStack(spacing: model.shelfSpacing.points) {
                                        ForEach(0..<columns, id: \.self) { column in
                                            let index = row * columns + column
                                            if index < items.count {
                                                itemControl(items[index], index: index, columns: columns)
                                            } else {
                                                Color.clear.accessibilityHidden(true)
                                            }
                                        }
                                    }
                                    .frame(height: rowHeight)
                                }
                            }
                        }
                        .clipped()
                        .shelfInkViewport()
                        .padding(ShelfMetrics.bodyInset)
                    }
                    HStack(spacing: 2) {
                        if toolsOnLeft {
                            tools(itemCount: max(1, items.count), columns: columns)
                            Spacer(minLength: 0)
                        }
                        if !items.isEmpty {
                            Text("\(items.count) 个项目")
                                .font(.caption)
                                .shelfInk(clearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment, secondary: true)
                                .padding(toolsOnLeft ? .trailing : .leading, 6)
                        }
                        if !toolsOnLeft {
                            Spacer(minLength: 0)
                            tools(itemCount: max(1, items.count), columns: columns)
                        }
                    }
                    .padding(.horizontal, ShelfMetrics.bodyInset)
                    .frame(height: ShelfMetrics.footerHeight)
                    .overlay(alignment: .top) { Divider() }
                }
            }
        }
        .frame(width: width, height: height)
        .shelfInkSurface(model.shelfAppearance)
    }

    private var toolsOnLeft: Bool { model.shelfToolsSide == .left }
    private var toolCount: Int { model.shelfLock.showsButton ? 2 : 1 }
    private var clearGlass: Bool { model.shelfAppearance.material.usesGlassForeground }

    private var emptyState: some View {
        let order = model.shelfStyle == .strip && toolsOnLeft ? toolCount : 0
        return ZStack {
            Label("收纳应用…", systemImage: "plus.circle")
                .font(.callout)
                .lineLimit(1)
                .shelfInk(clearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            ShelfTarget(label: "收纳应用", help: "从菜单栏应用中选择要收入下拉栏的项目", enabled: true,
                        focus: focus, order: order, row: 0, column: order, allowsRightClick: false) { _ in
                model.settingsPane = .apps
                model.showSettings?()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func itemControl(_ item: MenuItem, index: Int, columns: Int) -> some View {
        let image = model.shelfImage(for: item)
        let help = image == nil ? "选择此项目的图标" : model.shelfIconDescription(for: item)
        let itemName = model.shelfItemLabel(for: item)
        let glyphSize = model.shelfGlyphSize(for: item)
        let icon = ShelfItemGlyph(image: image, appearance: model.shelfAppearance, style: model.itemStyle(item.bundle),
                                  preserveOriginal: model.iconLibrary.hasOverride(item.bundle))
            .frame(maxWidth: glyphSize.width, maxHeight: glyphSize.height)
        let leadingTools = model.shelfStyle == .strip && toolsOnLeft ? toolCount : 0
        return ZStack {
            Group {
                switch model.shelfStyle {
                case .strip:
                    icon.padding(.horizontal, 2)
                case .grid:
                    VStack(spacing: 4) {
                        icon
                        Text(item.name).font(.caption).lineLimit(1)
                            .shelfInk(clearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary.opacity(clearGlass ? 0 : 0.48), in: RoundedRectangle(cornerRadius: 7))
                case .list:
                    HStack(spacing: 9) {
                        icon.frame(width: min(max(38, glyphSize.width), width * 0.42))
                        Text(item.name).font(.body).lineLimit(1)
                            .shelfInk(clearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment)
                        Spacer(minLength: 2)
                        Image(systemName: image == nil ? "slider.horizontal.3" : "chevron.forward")
                            .font(.caption2.weight(.semibold))
                            .shelfInk(clearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment, secondary: true)
                    }
                    .padding(.horizontal, 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            ShelfTarget(label: itemName, help: help, enabled: true,
                        focus: focus, order: index + leadingTools, row: index / columns,
                        column: index % columns + leadingTools,
                        allowsRightClick: image != nil) { right in
                if image == nil { model.configureIcon(item.bundle) }
                else { model.openItem(item, right: right) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func tools(itemCount: Int, columns: Int) -> some View {
        let strip = model.shelfStyle == .strip
        let row = strip ? 0 : (itemCount + columns - 1) / columns
        let firstOrder = strip && toolsOnLeft ? 0 : itemCount
        let firstColumn = toolsOnLeft ? 0 : (strip ? itemCount : max(0, columns - toolCount))
        if model.shelfLock.showsButton {
            let locked = model.shelfLock.isLocked
            tool(symbol: locked ? "lock.fill" : "lock.open", label: locked ? "解锁下拉栏" : "锁定下拉栏",
                 selected: locked, order: firstOrder, row: row, column: firstColumn) {
                model.toggleShelfLock()
            }
        }
        tool(symbol: "gearshape", label: "MBAR 设置", selected: false, order: firstOrder + toolCount - 1,
             row: row, column: firstColumn + toolCount - 1) {
            model.showSettings?()
        }
    }

    private func tool(symbol: String, label: String, selected: Bool, order: Int, row: Int, column: Int,
                      action: @escaping () -> Void) -> some View {
        ZStack {
            ShelfGlyph(systemName: symbol, onClearGlass: clearGlass, treatment: model.shelfAppearance.iconTreatment, selected: selected)
                .frame(width: 14, height: 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(selected ? Color.accentColor.opacity(clearGlass ? 0.19 : 0.14) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            ShelfTarget(label: label, help: "", enabled: true, focus: focus, order: order,
                        row: row, column: column, allowsRightClick: false) { _ in action() }
        }
        .frame(width: 28, height: 28)
    }
}

/// The panel focuses its host on opening so no menu item looks preselected.
final class ShelfHostingView: NSHostingView<ShelfView> {
    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.shift, .capsLock])
        if window?.firstResponder === self, event.keyCode == 48, modifiers.isEmpty,
           let coordinator = coordinator(in: self) {
            coordinator.enter(backwards: event.modifierFlags.contains(.shift))
        } else {
            super.keyDown(with: event)
        }
    }

    private func coordinator(in view: NSView) -> ShelfFocusCoordinator? {
        if let button = view as? ShelfButton { return button.focusCoordinator }
        for child in view.subviews {
            if let focus = coordinator(in: child) { return focus }
        }
        return nil
    }
}

@MainActor final class ShelfFocusCoordinator: ObservableObject {
    private struct Entry {
        weak var button: ShelfButton?
        let order: Int
        let row: Int
        let column: Int
    }
    private var entries: [ObjectIdentifier: Entry] = [:]

    func register(_ button: ShelfButton, order: Int, row: Int = 0, column: Int? = nil) {
        entries[ObjectIdentifier(button)] = Entry(button: button, order: order, row: row, column: column ?? order)
    }
    func unregister(_ button: ShelfButton) { entries.removeValue(forKey: ObjectIdentifier(button)) }

    private var available: [Entry] {
        entries.values.filter { $0.button?.isEnabled == true }.sorted { $0.order < $1.order }
    }

    func enter(backwards: Bool) {
        let entries = available
        guard let button = (backwards ? entries.last : entries.first)?.button else { return }
        button.window?.makeFirstResponder(button)
    }
    func moveFocus(from current: ShelfButton, backwards: Bool) {
        let buttons = available.compactMap(\.button)
        guard let index = buttons.firstIndex(where: { $0 === current }) else { return }
        let next = (index + (backwards ? -1 : 1) + buttons.count) % buttons.count
        current.window?.makeFirstResponder(buttons[next])
    }

    func moveFocus(from current: ShelfButton, horizontal: Int, vertical: Int) {
        guard let origin = entries[ObjectIdentifier(current)] else { return }
        let target: Entry?
        if vertical == 0 {
            target = available.filter { $0.row == origin.row && ($0.column - origin.column) * horizontal > 0 }
                .min { abs($0.column - origin.column) < abs($1.column - origin.column) }
        } else {
            target = available.filter { ($0.row - origin.row) * vertical > 0 }.min {
                (abs($0.row - origin.row), abs($0.column - origin.column)) <
                (abs($1.row - origin.row), abs($1.column - origin.column))
            }
        }
        if let button = target?.button { current.window?.makeFirstResponder(button) }
    }
}

/// Native input over the SwiftUI label retains first-click, right-click and VoiceOver button behavior.
private struct ShelfTarget: NSViewRepresentable {
    let label: String
    let help: String
    let enabled: Bool
    let focus: ShelfFocusCoordinator
    let order: Int
    let row: Int
    let column: Int
    let allowsRightClick: Bool
    let action: (Bool) -> Void

    func makeNSView(context: Context) -> ShelfButton {
        let button = ShelfButton()
        button.isBordered = false
        button.title = ""
        button.focusRingType = .none
        button.target = button
        button.action = #selector(ShelfButton.invoke)
        return button
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ShelfButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 28, height: 28))
    }
    func updateNSView(_ button: ShelfButton, context: Context) {
        if button.isEnabled != enabled { button.isEnabled = enabled }
        let tip = help.isEmpty ? label : "\(label)\n\(help)"
        if button.toolTip != tip {
            button.toolTip = tip
            button.setAccessibilityLabel(label)
            button.setAccessibilityHelp(help)
        }
        button.callback = action
        button.allowsRightClick = allowsRightClick
        button.focusCoordinator = focus
        focus.register(button, order: order, row: row, column: column)
    }
    static func dismantleNSView(_ button: ShelfButton, coordinator: ()) { button.focusCoordinator?.unregister(button) }
}

final class ShelfButton: NSButton {
    var callback: ((Bool) -> Void)?
    weak var focusCoordinator: ShelfFocusCoordinator?
    var allowsRightClick = true
    private var hoverArea: NSTrackingArea?
    private var hovered = false { didSet { if oldValue != hovered { needsDisplay = true } } }

    override var acceptsFirstResponder: Bool { isEnabled }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc func invoke() { if isEnabled { callback?(false) } }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control), allowsRightClick {
            if isEnabled { callback?(true) }
        } else { super.mouseDown(with: event) }
    }
    override func rightMouseDown(with event: NSEvent) { if isEnabled && allowsRightClick { callback?(true) } }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        if event.keyCode == 48, modifiers.subtracting(.shift).isEmpty, let focusCoordinator {
            focusCoordinator.moveFocus(from: self, backwards: modifiers.contains(.shift))
            return
        }
        guard modifiers.isEmpty else { super.keyDown(with: event); return }
        switch event.keyCode {
        case 123: focusCoordinator?.moveFocus(from: self, horizontal: -1, vertical: 0)
        case 124: focusCoordinator?.moveFocus(from: self, horizontal: 1, vertical: 0)
        case 125: focusCoordinator?.moveFocus(from: self, horizontal: 0, vertical: 1)
        case 126: focusCoordinator?.moveFocus(from: self, horizontal: 0, vertical: -1)
        case 36, 49, 76: if !event.isARepeat { invoke() }
        default: super.keyDown(with: event)
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // inVisibleRect already tracks scroll and resize. Reinstalling the
        // tracking area on every layout pass adds avoidable pointer work.
        if hoverArea == nil {
            let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil)
            addTrackingArea(area)
            hoverArea = area
        }
        if let window {
            hovered = visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
        }
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 6, yRadius: 6)
        if isEnabled && (isHighlighted || hovered) {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.18 : 0.08).setFill()
            path.fill()
        }
        if window?.firstResponder === self {
            NSColor.keyboardFocusIndicatorColor.setStroke()
            path.lineWidth = 2
            path.stroke()
        }
    }
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { scrollToVisible(bounds); needsDisplay = true }
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return super.resignFirstResponder()
    }
}
