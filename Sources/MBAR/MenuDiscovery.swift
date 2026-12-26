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
struct CaptureLayout {
    var items: [MenuItem]
    var overflow: UUID?
    var display: CGRect?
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
    /// Passive geometry only. Unlike captureFrames, this never invokes overflow or changes visibility.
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
        let eligible = items.filter {
            guard !cancellation.cancelled, NSRunningApplication(processIdentifier: $0.pid)?.bundleIdentifier == $0.bundle else { return false }
            let root = AXUIElementCreateApplication($0.pid); AXUIElementSetMessagingTimeout(root, 0.15)
            let leaves = extras(root)
            return $0.hostedOnly ? leaves.isEmpty : leaves.count == 1 && CFEqual(leaves[0], $0.element)
        }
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
    /// Reveals only the system overflow needed for already-allowed items.
    /// The app's visibility assertion decides which bundles may be shown.
    func captureFrames(_ items: [MenuItem], preferredDisplay: CGRect?) async -> CaptureLayout {
        let cancellation = CaptureCancellation()
        return await withTaskCancellationHandler(operation: {
          await withCheckedContinuation { continuation in
            queue.async {
                var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
                var count: UInt32 = 0
                CGGetActiveDisplayList(16, &displayIDs, &count)
                var displays = displayIDs.prefix(Int(count)).map { CGDisplayBounds($0) }
                if let preferredDisplay {
                    displays.sort { a, b in a == preferredDisplay && b != preferredDisplay }
                }
                let grouped = Dictionary(grouping: items, by: \.pid)
                let singleItems = items.filter { grouped[$0.pid]?.count == 1 }
                let deadline = Date().addingTimeInterval(2.5)
                var found: [String: CGRect] = [:]
                var triedOverflow = false
                var lease: UUID?
                let targetDisplay = preferredDisplay ?? displays.first
                repeat {
                    if cancellation.cancelled { break }
                    var pass: [String: CGRect] = [:]
                    for display in displays { pass.merge(Self.hostedFrames(singleItems, display: display)) { old, _ in old } }
                    let allStable = pass.count == singleItems.count && pass.allSatisfy { found[$0.key] == $0.value }
                    found = pass
                    if allStable { break }
                    if !triedOverflow, let display = targetDisplay {
                        triedOverflow = Self.revealOverflow(display: display) // Missing button during reflow is not a completed attempt.
                        if triedOverflow { lease = self.overflowLease.claim() }
                    }
                    Thread.sleep(forTimeInterval: 0.08)
                } while Date() < deadline
                Thread.sleep(forTimeInterval: 0.08)
                var current: [String: CGRect] = [:]
                for display in displays { current.merge(Self.hostedFrames(singleItems, display: display)) { old, _ in old } }
                let stable: [MenuItem] = singleItems.compactMap { item in
                    guard let first = found[item.id], let latest = current[item.id],
                          let display = displays.first(where: { $0.contains(latest) }),
                          ClickGeometry.point(first: first, current: latest, screen: display) != nil else { return nil }
                    var copy = item; copy.frame = latest; return copy
                }
                continuation.resume(returning: CaptureLayout(items: cancellation.cancelled ? [] : stable, overflow: lease, display: targetDisplay))
            }
          }
        }, onCancel: { cancellation.cancel() })
    }
    /// Always called, including after cancellation. An older capture cannot
    /// collapse an overflow that a newer capture has taken ownership of.
    func restoreOverflow(_ layout: CaptureLayout) async {
        guard let token = layout.overflow, let display = layout.display else { return }
        await withCheckedContinuation { continuation in
            queue.async {
                if self.overflowLease.consume(token) { _ = Self.setOverflow(expanded: false, display: display) }
                continuation.resume()
            }
        }
    }
    func validateCaptureFrames(_ items: [MenuItem]) async -> [MenuItem] {
        await withCheckedContinuation { continuation in
            queue.async {
                var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
                var count: UInt32 = 0
                CGGetActiveDisplayList(16, &displayIDs, &count)
                let displays = displayIDs.prefix(Int(count)).map { CGDisplayBounds($0) }
                var verified: [MenuItem] = []
                for display in displays {
                    let current = Self.hostedFrames(items, display: display)
                    for item in items where item.frame.map({ display.contains($0) }) == true {
                        guard ClickGeometry.point(first: item.frame, current: current[item.id], screen: display) != nil else { continue }
                        verified.append(item)
                    }
                }
                continuation.resume(returning: verified)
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
    private static func revealOverflow(display: CGRect) -> Bool {
        setOverflow(expanded: true, display: display)
    }
    private static func setOverflow(expanded: Bool, display: CGRect) -> Bool {
        var candidates: [AXUIElement] = []
        for window in hostWindows() {
            for child in children(window) where role(child) == kAXButtonRole {
                guard let rect = frame(child), display.contains(rect) else { continue }
                let text = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { attribute(child, $0) as? String }
                let hideNames = ["Hide Menu Bar Items", "Hide Hidden Menu Bar Items", "隐藏菜单栏项目", "隐藏菜单栏项"]
                let showNames = ["Show Hidden Menu Bar Items", "显示隐藏的菜单栏项目", "显示隐藏的菜单栏项"]
                if text.contains(where: { (expanded ? hideNames : showNames).contains($0) }) { continue }
                if text.contains(where: { (expanded ? showNames : hideNames).contains($0) }) { candidates.append(child) }
            }
        }
        guard let button = candidates.first else { return false }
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
