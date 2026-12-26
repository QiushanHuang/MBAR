import MBARCore
import AppKit
import ApplicationServices

@MainActor final class ShelfStatusText {
    static let bundleID = "io.github.clash-verge-rev.clash-verge-rev"
    static var sourceDescription: String { L("live.clashSpeed") }

    private let readTitle: @MainActor (MenuItem) async -> String?

    init(readTitle: (@MainActor (MenuItem) async -> String?)? = nil) {
        self.readTitle = readTitle ?? { item in
            let request = Task.detached(priority: .utility) { Self.currentTitle(of: item) }
            return await withTaskCancellationHandler {
                await request.value
            } onCancel: { request.cancel() }
        }
    }

    static func canRead(_ item: MenuItem, library: IconLibrary) -> Bool {
        !library.hasOverride(item.bundle)
            && (library.verifiedStatusGlyph(for: item) != nil || !metricLines(item.title).isEmpty)
    }

    func samples(for items: [MenuItem], library: IconLibrary,
                 previous: [String: ShelfLiveImage]) async -> [String: ShelfLiveImage] {
        var result: [String: ShelfLiveImage] = [:]
        for item in items {
            guard !Task.isCancelled else { return [:] }
            // Only query other processes that exposed a recognized metric in
            // the last discovery pass. Never render arbitrary AX titles.
            guard Self.canRead(item, library: library) else { continue }
            let glyph = library.verifiedStatusGlyph(for: item)
            let title = await readTitle(item)
            guard !Task.isCancelled, let title, !library.hasOverride(item.bundle),
                  library.verifiedStatusGlyph(for: item) === glyph else { continue }
            let lines = glyph == nil ? Self.metricLines(title) : Self.rateLines(title)
            guard !lines.isEmpty else { continue }
            let source = glyph == nil ? L("status.liveReadingViaAccessibility") : Self.sourceDescription
            let value = lines.joined(separator: L("punctuation.comma"))
            if let last = previous[item.id], last.belongs(to: item), last.statusGlyph === glyph,
               last.source == source, last.value == value {
                result[item.id] = last
                continue
            }
            result[item.id] = ShelfLiveImage(Self.render(glyph, lines: lines), item: item,
                                              source: source, value: value, statusGlyph: glyph)
        }
        return result
    }

    private nonisolated static let ratePattern = #"^(?:[↑↓⬆⬇▲▼]\s*)?[0-9]{1,8}(?:[.,][0-9]{1,3})?\s*(?:[KMGT](?:i?B)?|B)/s$"#
    private nonisolated static let metricPattern: String = {
        let metric = #"(?:(?:CPU|GPU|RAM|MEM|Memory|Battery)(?:\s+(?:Usage|Level|Utilization))?|(?:CPU|GPU|内存|电池|电量)(?:使用率|占用率|占用|电量)?)"#
        let percent = #"(?:100(?:[.,]0{1,2})?|[0-9]{1,2}(?:[.,][0-9]{1,2})?)\s*%"#
        return "^(?:\(metric)\\s*[:：]?\\s*\(percent)|\(percent)\\s*\(metric))$"
    }()

    nonisolated static func metricLines(_ title: String) -> [String] { readings(title, ratesOnly: false) }
    nonisolated static func rateLines(_ title: String) -> [String] { readings(title, ratesOnly: true) }

    private nonisolated static func readings(_ title: String, ratesOnly: Bool) -> [String] {
        guard title.utf8.count <= 96 else { return [] }
        let percent = !ratesOnly && title.contains("%")
        // Most hidden items expose only an app name. Avoid splitting and
        // regular expression work for those titles on every status refresh.
        guard percent || title.contains("/s") else { return [] }
        let lines = title.split(whereSeparator: { $0 == "|" || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard (1...2).contains(lines.count) else { return [] }
        let pattern = percent ? metricPattern : ratePattern
        let options: String.CompareOptions = percent ? [.regularExpression, .caseInsensitive] : .regularExpression
        if lines.allSatisfy({ $0.range(of: pattern, options: options) != nil }) { return lines }
        // Some extras expose a stacked percentage and label ("48%\nMEM").
        if percent, lines.count == 2 {
            let joined = lines.joined(separator: " ")
            if joined.range(of: metricPattern, options: options) != nil { return [joined] }
        }
        return []
    }

    /// Recheck only this app and its sole status item. Treat disappearance, replacement
    /// (including a new element at the old index), and an unreadable AX title as unavailable.
    private nonisolated static func currentTitle(of item: MenuItem) -> String? {
        guard !Task.isCancelled, AXIsProcessTrusted(),
              let process = NSRunningApplication(processIdentifier: item.pid),
              process.bundleIdentifier == item.bundle, !process.isTerminated else { return nil }
        let root = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        guard !Task.isCancelled, let bar = MenuDiscovery.attribute(root, kAXExtrasMenuBarAttribute),
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        let extras = bar as! AXUIElement
        AXUIElementSetMessagingTimeout(extras, 0.15)
        guard !Task.isCancelled else { return nil }
        let children = MenuDiscovery.children(extras)
        guard !Task.isCancelled, children.count == 1, let leaf = children.first, CFEqual(leaf, item.element) else { return nil }
        AXUIElementSetMessagingTimeout(leaf, 0.15)
        return MenuDiscovery.liveTitle(of: leaf, fallback: "")
    }

    static func render(_ icon: NSImage?, lines: [String]) -> NSImage {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium), .foregroundColor: NSColor.black
        ]
        let width = ceil(lines.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0)
        let textX = icon.map { $0.size.width + 4 } ?? 0
        let size = NSSize(width: textX + width, height: 24)
        let output = NSImage(size: size, flipped: false) { _ in
            if let icon {
                icon.draw(in: NSRect(x: 0, y: (size.height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height))
            }
            for (index, line) in lines.enumerated() {
                let y: CGFloat = lines.count == 1 ? 6 : (index == 0 ? 12 : 1)
                (line as NSString).draw(at: NSPoint(x: textX, y: y), withAttributes: attributes)
            }
            return true
        }
        output.isTemplate = true
        return output
    }
}
