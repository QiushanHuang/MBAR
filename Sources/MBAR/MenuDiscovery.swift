import AppKit
import ApplicationServices
import MBARCore

struct MenuItem: Equatable {
    let id: String
    let bundle: String
    let name: String
    let title: String
    let pid: pid_t
    let element: AXUIElement
    var frame: CGRect? // Quartz coordinates, refreshed before using.
    var hostedOnly = false

    static func == (lhs: MenuItem, rhs: MenuItem) -> Bool {
        lhs.id == rhs.id && lhs.bundle == rhs.bundle && lhs.pid == rhs.pid && lhs.title == rhs.title
            && lhs.hostedOnly == rhs.hostedOnly
            && lhs.name == rhs.name && lhs.frame == rhs.frame && CFEqual(lhs.element, rhs.element)
    }
}
struct MenuSnapshot {
    var items: [MenuItem]
    var error: String?

    /// Hiding can remove the only host button for an app with no Extras bar.
    /// Keep its settings row addressable while MBAR hides that exact process.
    /// A retained reference cannot authorize a click or crop without fresh AX.
    func retainingHosted(_ previous: [MenuItem], whileHidden: (MenuItem) -> Bool) -> [MenuItem] {
        guard previous.contains(where: \.hostedOnly) else { return items }
        let seen = Set(items.map(\.bundle))
        let retained = previous.filter { $0.hostedOnly && !seen.contains($0.bundle) && whileHidden($0) }
        guard !retained.isEmpty else { return items }
        return (items + retained).sorted {
            ShelfOrderKey(name: $0.name, id: $0.id) < ShelfOrderKey(name: $1.name, id: $1.id)
        }
    }
}
struct SnapshotOverflow {
    let token: UUID
    let display: CGRect
    let pid: pid_t
    let openedAt = ProcessInfo.processInfo.systemUptime
}
private final class CaptureCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func cancel() { lock.lock(); value = true; lock.unlock() }
}

// All cross-process AX calls run on this serial background queue, never the UI thread.
// Overflow ownership is accessed exclusively on queue.
final class MenuDiscovery: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.qiushan.MBAR.accessibility", qos: .userInitiated)
    private var overflowLease = OverflowLease() // Confined to queue.
    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
    static func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    static func role(_ element: AXUIElement) -> String {
        attribute(element, kAXRoleAttribute) as? String ?? ""
    }
    static func frame(_ element: AXUIElement) -> CGRect? {
        if let value = attribute(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID() {
            var rect = CGRect.zero
            if AXValueGetValue(value as! AXValue, .cgRect, &rect) { return rect }
        }
        guard let p = attribute(element, kAXPositionAttribute), let s = attribute(element, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero; var size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
    private static func extras(_ root: AXUIElement) -> [AXUIElement] {
        if let bar = attribute(root, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() {
            let menuBar = bar as! AXUIElement
            AXUIElementSetMessagingTimeout(menuBar, 0.15)
            return children(menuBar)
        }
        return [] // Never confuse an application's File/Edit menu with status items.
    }
    static func statusTitle(fallback: String, read: (String) -> String?) -> String {
        for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute] {
            if let value = read(key), !value.isEmpty { return value }
        }
        return fallback
    }

    static func liveTitle(of element: AXUIElement, fallback: String) -> String {
        // Read the AX fields together. Only a recognized metric may replace
        // the public title. Never echo arbitrary values or help text.
        let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute,
                     kAXValueAttribute, kAXHelpAttribute]
        var values: CFArray?
        if AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values) == .success,
           let fields = values as? [Any], fields.count == names.count {
            let fieldsByName = Dictionary(uniqueKeysWithValues: zip(names, fields.map { item in
                (item as? String) ?? (item as? NSAttributedString)?.string ?? ""
            }))
            return displayTitle(fallback: fallback, fields: fieldsByName)
        }
        return statusTitle(fallback: fallback) { attribute(element, $0) as? String }
    }

    static func displayTitle(fallback: String, fields: [String: String]) -> String {
        let title = statusTitle(fallback: fallback) { fields[$0] }
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute]
        for name in labels {
            guard let value = fields[name] else { continue }
            if !ShelfStatusText.metricLines(value).isEmpty { return value }
        }
        if let value = fields[kAXValueAttribute], value.utf8.count <= 24, value.contains("%") {
            for name in [kAXTitleAttribute, kAXDescriptionAttribute] {
                guard let label = fields[name], !label.isEmpty, label.utf8.count <= 36 else { continue }
                let combined = label + " " + value
                if !ShelfStatusText.metricLines(combined).isEmpty { return combined }
            }
        }
        return title
    }

    static func itemID(bundle: String, pid: pid_t, index: Int, multipleProcesses: Bool) -> String {
        multipleProcesses ? "\(bundle)#pid-\(pid)-\(index)" : "\(bundle)#\(index)"
    }

    func scan(completion: @escaping (MenuSnapshot) -> Void) {
        scan(includeGeometry: true, completion: completion)
    }

    /// Only diagnostics need the host geometry here. Clicks and native reads
    /// always validate fresh frames; a scan-time rectangle cannot authorize them.
    func scan(includeGeometry: Bool, completion: @escaping (MenuSnapshot) -> Void) {
        queue.async {
            guard AXIsProcessTrusted() else {
                DispatchQueue.main.async { completion(MenuSnapshot(items: [], error: L("discovery.allowMBARInSystemSettingsPrivacy"))) }; return
            }
            let apps = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated && $0.processIdentifier > 0 }
            var items: [MenuItem] = []
            var frames: [pid_t: [CGRect]] = [:]
            var hosted: [pid_t: [AXUIElement]] = [:]
            // Some status apps expose a hosted button without an Extras bar.
            // Keep host children only as a fallback for those owners.
            if let agent = apps.first(where: { $0.bundleIdentifier == "com.apple.MenuBarAgent" }) {
                let root = AXUIElementCreateApplication(agent.processIdentifier)
                AXUIElementSetMessagingTimeout(root, 0.2)
                for window in Self.children(root) where Self.role(window) == kAXWindowRole {
                    for group in Self.children(window) {
                        AXUIElementSetMessagingTimeout(group, 0.2)
                        let rect = includeGeometry ? Self.frame(group) : nil
                        for child in Self.children(group) {
                            var pid: pid_t = 0; AXUIElementGetPid(child, &pid)
                            guard pid != agent.processIdentifier, pid > 0 else { continue }
                            if let rect, rect.width > 0, rect.height > 0 { frames[pid, default: []].append(rect) }
                            if hosted[pid]?.contains(where: { CFEqual($0, child) }) != true {
                                hosted[pid, default: []].append(child)
                            }
                        }
                    }
                }
            }
            var discovered: [(app: NSRunningApplication, bundle: String, leaves: [AXUIElement], hostedOnly: Bool)] = []
            for app in apps {
                guard let bundle = app.bundleIdentifier, bundle != Bundle.main.bundleIdentifier,
                      !bundle.hasPrefix("com.apple.") else { continue }
                let root = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(root, 0.15)
                let leaves = Self.extras(root)
                if !leaves.isEmpty {
                    discovered.append((app, bundle, leaves, false))
                } else if let candidates = hosted[app.processIdentifier] {
                    let buttons = candidates.filter { element in
                        AXUIElementSetMessagingTimeout(element, 0.15)
                        guard [kAXButtonRole, kAXMenuBarItemRole].contains(Self.role(element)) else { return false }
                        var actions: CFArray?
                        return AXUIElementCopyActionNames(element, &actions) == .success
                            && (actions as? [String])?.contains(kAXPressAction) == true
                    }
                    guard buttons.count == 1 else { continue }
                    discovered.append((app, bundle, buttons, true))
                }
            }
            let counts = Dictionary(grouping: discovered, by: { $0.bundle }).mapValues(\.count)
            for (app, bundle, leaves, hostedOnly) in discovered {
                for (index, leaf) in leaves.enumerated() {
                    AXUIElementSetMessagingTimeout(leaf, 0.2)
                    let title = Self.liveTitle(of: leaf, fallback: app.localizedName ?? bundle)
                    // One item can have one group per screen. Multiple-item apps are disambiguated by AX action, not guessed coordinates.
                    let frame = leaves.count == 1 ? frames[app.processIdentifier]?.first : nil
                    let id = Self.itemID(bundle: bundle, pid: app.processIdentifier, index: index,
                                         multipleProcesses: counts[bundle] != 1)
                    items.append(MenuItem(id: id, bundle: bundle, name: app.localizedName ?? bundle,
                                          title: title, pid: app.processIdentifier, element: leaf, frame: frame,
                                          hostedOnly: hostedOnly))
                }
            }
            let result = MenuSnapshot(items: items.sorted {
                ShelfOrderKey(name: $0.name, id: $0.id) < ShelfOrderKey(name: $1.name, id: $1.id)
            }, error: nil)
            DispatchQueue.main.async { completion(result) }
        }
    }
    private static func isCurrentSingleItem(_ item: MenuItem) -> Bool {
        guard NSRunningApplication(processIdentifier: item.pid)?.bundleIdentifier == item.bundle else { return false }
        let root = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        let leaves = extras(root)
        return item.hostedOnly ? leaves.isEmpty : leaves.count == 1 && CFEqual(leaves[0], item.element)
    }
    /// Passive geometry never invokes overflow or changes visibility.
    func visibleFrames(_ items: [MenuItem], display preferredDisplay: CGRect? = nil) async -> [MenuItem] {
        let cancellation = CaptureCancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async {
                    continuation.resume(returning: Self.visibleFrames(items, preferredDisplay: preferredDisplay, cancellation: cancellation))
                }
            }
        } onCancel: { cancellation.cancel() }
    }
    private static func visibleFrames(_ items: [MenuItem], preferredDisplay: CGRect?, cancellation: CaptureCancellation) -> [MenuItem] {
        guard !cancellation.cancelled, AXIsProcessTrusted() else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return [] }
        let displays = ids.prefix(Int(count)).sorted { $0 == CGMainDisplayID() && $1 != CGMainDisplayID() }
            .map { CGDisplayBounds($0) }.filter { preferredDisplay == nil || $0 == preferredDisplay }
        // Confirm the app still exposes exactly one item; PID alone cannot disambiguate multiple buttons.
        let eligible = items.filter { !cancellation.cancelled && isCurrentSingleItem($0) }
        guard !eligible.isEmpty else { return [] }
        var results: [MenuItem] = []
        for display in displays {
            guard !cancellation.cancelled else { return [] }
            let positions = hostedFrames(eligible, display: display)
            for item in eligible where !results.contains(where: { $0.id == item.id }) {
                guard let frame = positions[item.id] else { continue }
                var copy = item; copy.frame = frame; results.append(copy)
            }
        }
        return results
    }
    /// Only the requested slot needs to settle. Clocks and meters can keep changing.
    /// AX positions can settle a few frames before the compositor.
    func waitForSnapshotTarget(_ item: MenuItem) async throws {
        let start = ProcessInfo.processInfo.systemUptime
        var gate = NativeTransitionGate(startedAt: start)
        while ProcessInfo.processInfo.systemUptime - start < 1.15 {
            try Task.checkCancellation()
            let current = await visibleFrames([item]).first?.frame
            if gate.observe(current.map { [NSStringFromRect($0)] }, at: ProcessInfo.processInfo.systemUptime) { return }
            try await Task.sleep(for: .milliseconds(65))
        }
    }

    /// Only the explicit read button can open overflow. Missing or ambiguous
    /// controls are not a reason to post a mouse click at an estimated point.
    func openSnapshotOverflow(_ item: MenuItem, displays: [CGRect]) async -> SnapshotOverflow? {
        let cancellation = CaptureCancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async {
                    guard !cancellation.cancelled, AXIsProcessTrusted(), Self.isCurrentSingleItem(item),
                          let agent = Self.menuBarAgent() else { continuation.resume(returning: nil); return }
                    for display in displays {
                        if Self.hostedFrames([item], display: display)[item.id] != nil {
                            continuation.resume(returning: nil)
                            return
                        }
                    }
                    let windows = Self.hostWindows(process: agent)
                    for display in displays {
                        guard let button = Self.overflowButton(in: windows, on: display, expanded: false),
                              !cancellation.cancelled,
                              AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else { continue }
                        continuation.resume(returning: SnapshotOverflow(token: self.overflowLease.claim(), display: display,
                                                                        pid: agent.processIdentifier))
                        return
                    }
                    continuation.resume(returning: nil)
                }
            }
        } onCancel: { cancellation.cancel() }
    }

    /// Run even after cancellation. Never collapse an expansion left open by
    /// the user or send a stale action to a replacement MenuBarAgent.
    func closeSnapshotOverflow(_ owned: SnapshotOverflow) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.overflowLease.consume(owned.token) else { continuation.resume(returning: true); return }
                for _ in 0..<8 {
                    guard let agent = Self.menuBarAgent(), agent.processIdentifier == owned.pid
                    else { continuation.resume(returning: true); return }
                    let windows = Self.hostWindows(process: agent)
                    if let button = Self.overflowButton(in: windows, on: owned.display, expanded: true) {
                        continuation.resume(returning: AXUIElementPerformAction(button, kAXPressAction as CFString) == .success)
                        return
                    }
                    // A cancellation can arrive while the expander still
                    // reports its old title. Do not leave that animation open.
                    if ProcessInfo.processInfo.systemUptime - owned.openedAt > 0.25,
                       Self.overflowButton(in: windows, on: owned.display, expanded: false) != nil {
                        continuation.resume(returning: true)
                        return
                    }
                    Thread.sleep(forTimeInterval: 0.05)
                }
                continuation.resume(returning: false)
            }
        }
    }


    func waitForStableLayout(display: CGRect?) async -> Bool {
        var gate = NativeTransitionGate(startedAt: ProcessInfo.processInfo.systemUptime)
        let deadline = ProcessInfo.processInfo.systemUptime + 2.5
        while !Task.isCancelled, ProcessInfo.processInfo.systemUptime < deadline {
            let signature: [String] = await withCheckedContinuation { continuation in
                queue.async {
                    guard let host = NSWorkspace.shared.runningApplications.first(where: {
                        $0.bundleIdentifier == "com.apple.MenuBarAgent" && !$0.isTerminated && $0.processIdentifier > 0
                    }) else { continuation.resume(returning: []); return }
                    let windows = Self.hostWindows(process: host)
                    let signature = windows.flatMap { window in
                        Self.children(window).compactMap { group -> String? in
                            guard let rect = Self.frame(group), rect.width > 0, rect.height > 0,
                                  display.map({ $0.contains(rect) }) ?? true else { return nil }
                            // Geometry only; live titles must not prevent a static capture.
                            return "\(host.processIdentifier):\(rect.minX.rounded()),\(rect.minY.rounded()),\(rect.width.rounded()),\(rect.height.rounded())"
                        }
                    }.sorted()
                    continuation.resume(returning: signature)
                }
            }
            if gate.observe(signature, at: ProcessInfo.processInfo.systemUptime) { return true }
            do { try await Task.sleep(nanoseconds: 60_000_000) } catch { return false }
        }
        return false
    }
    func press(_ item: MenuItem, right: Bool, preferredDisplay: CGRect?, completion: @escaping (Bool, String?) -> Void) {
        queue.async {
            // macOS 27 may report AXPress success for an off-screen status item
            // without opening its menu. Prefer a fresh, verified host position.
            let display = preferredDisplay ?? (item.hostedOnly ? CGDisplayBounds(CGMainDisplayID()) : nil)
            if let display, Self.clickHostedItem(item, right: right, display: display) {
                NSLog("MBAR native click sent %@", item.bundle)
                DispatchQueue.main.async { completion(true, nil) }; return
            }
            if item.hostedOnly {
                // A retained host button may have been replaced during hiding.
                // Never invoke an old host reference after verification fails.
                DispatchQueue.main.async { completion(false, NativeReadError.changed.localizedDescription) }
                return
            }
            var actions: CFArray?
            AXUIElementCopyActionNames(item.element, &actions)
            let available = actions as? [String] ?? []
            let action = right ? kAXShowMenuAction : kAXPressAction
            NSLog("MBAR action %@ available=%@ requested=%@", item.bundle, available.joined(separator: ","), action)
            guard available.contains(action) else {
                DispatchQueue.main.async { completion(false, right ? L("discovery.thisAppHasNoRightClick") : L("discovery.thisAppHasNoAccessibilityClick")) }; return
            }
            let result = AXUIElementPerformAction(item.element, action as CFString)
            NSLog("MBAR action result %@ code=%d", item.bundle, result.rawValue)
            DispatchQueue.main.async { completion(result == .success, result == .success ? nil : L("discovery.macosCouldNotOpenTheMenu", result.rawValue)) }
        }
    }
    private static func hostWindows(process: NSRunningApplication? = nil) -> [AXUIElement] {
        guard let agent = process ?? NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.MenuBarAgent" }) else { return [] }
        let root = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)
        return children(root).filter { role($0) == kAXWindowRole }
    }
    private static func hostedFrame(_ item: MenuItem, display: CGRect) -> CGRect? {
        // Multiple buttons in one application cannot be mapped by PID alone.
        let root = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(root, 0.2)
        let leaves = extras(root)
        guard item.hostedOnly ? leaves.isEmpty : leaves.count == 1 && CFEqual(leaves[0], item.element) else { return nil }
        return hostedFrames([item], display: display)[item.id]
    }
    private static func hostedFrames(_ items: [MenuItem], display: CGRect) -> [String: CGRect] {
        struct Group { let rect: CGRect; let owners: Set<pid_t>; let elements: [AXUIElement] }
        var samples: [pid_t: [HostedFrameSample]] = [:]
        let wanted = Set(items.map(\.pid))
        for window in hostWindows() {
            let groups: [Group] = children(window).compactMap { group in
                guard let rect = frame(group), display.contains(rect), rect.height > 2, rect.width > 2 else { return nil }
                let elements = children(group)
                let owners = Set(elements.compactMap { child -> pid_t? in
                    var pid: pid_t = 0; AXUIElementGetPid(child, &pid); return pid > 0 ? pid : nil
                })
                return Group(rect: rect, owners: owners, elements: elements)
            }
            for pid in wanted {
                var candidates: [CGRect] = []
                for group in groups where group.owners.contains(pid) {
                    if !candidates.contains(group.rect) { candidates.append(group.rect) }
                }
                if candidates.count == 1, let rect = candidates.first {
                    if let fallback = items.first(where: { $0.pid == pid && $0.hostedOnly }),
                       !groups.contains(where: { group in
                           group.rect == rect && group.elements.contains { CFEqual($0, fallback.element) }
                       }) { continue }
                    samples[pid, default: []].append(.init(frame: rect, neighbours: groups.filter { !$0.owners.contains(pid) }.map(\.rect)))
                }
            }
        }
        var result: [String: CGRect] = [:]
        for item in items {
            if let rect = HostedGeometry.resolve(samples[item.pid] ?? [], screen: display) { result[item.id] = rect }
        }
        return result
    }
    private static func menuBarAgent() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "com.apple.MenuBarAgent" && !$0.isTerminated }
    }

    static func overflowExpanded(labels: [String]) -> Bool? {
        let open = ["Show Hidden Menu Bar Items", "Show Menu Bar Items", "显示隐藏的菜单栏项目", "显示隐藏的菜单栏项", "显示菜单栏项目", "显示菜单栏项"]
        let close = ["Hide Menu Bar Items", "Hide Hidden Menu Bar Items", "隐藏菜单栏项目", "隐藏菜单栏项"]
        let canOpen = labels.contains(where: open.contains)
        let canClose = labels.contains(where: close.contains)
        guard canOpen != canClose else { return nil }
        return canClose
    }

    private static func overflowButton(in windows: [AXUIElement], on display: CGRect, expanded: Bool) -> AXUIElement? {
        var match: AXUIElement?
        for window in windows {
            for child in children(window) where role(child) == kAXButtonRole {
                guard let rect = frame(child), display.contains(rect), rect.width > 1, rect.height > 1,
                      rect.maxY <= display.minY + 80 else { continue }
                let labels = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { attribute(child, $0) as? String }
                guard let state = overflowExpanded(labels: labels) else { continue }
                guard state == expanded else { return nil }
                if let match, !CFEqual(match, child) { return nil }
                match = child
            }
        }
        return match
    }

    private static func revealOverflow(display: CGRect) -> Bool {
        guard let button = overflowButton(in: hostWindows(), on: display, expanded: false) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    private static func clickHostedItem(_ item: MenuItem, right: Bool, display: CGRect) -> Bool {
        var initial = hostedFrame(item, display: display)
        if initial == nil, revealOverflow(display: display) {
            let deadline = Date().addingTimeInterval(0.8)
            repeat {
                Thread.sleep(forTimeInterval: 0.05)
                initial = hostedFrame(item, display: display)
            } while initial == nil && Date() < deadline
        }
        guard let first = initial else { return false }
        Thread.sleep(forTimeInterval: 0.06)
        guard let point = ClickGeometry.point(first: first, current: hostedFrame(item, display: display), screen: display),
              let source = CGEventSource(stateID: .combinedSessionState) else { return false }
        let button: CGMouseButton = right ? .right : .left
        guard let down = CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseDown : .leftMouseDown, mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseUp : .leftMouseUp, mouseCursorPosition: point, mouseButton: button) else { return false }
        // One exact click; no drag, cursor lock, event interception or retry.
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        down.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.025)
        up.post(tap: .cghidEventTap)
        return true
    }

}
