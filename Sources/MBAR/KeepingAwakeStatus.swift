import AppKit
import Darwin
import MBARCore

/// Read-only adapter for KeepingYouAwake. Only an exact child of the
/// configured application counts. A system-wide caffeinate process could
/// belong to a completely unrelated task.
enum KeepingAwakeStatus {
    static func resolve(helper: Bool?, help: String?) -> Bool? {
        let title = help?.lowercased() ?? ""
        let hint: Bool?
        if title.contains("click to allow sleep") || title.contains("点按以允许进入睡眠模式") { hint = true }
        else if title.contains("click to prevent sleep") || title.contains("点按以防止进入睡眠模式") { hint = false }
        else { hint = nil }
        if let helper, let hint, helper != hint { return nil }
        return helper ?? hint
    }

    static func read(_ item: MenuItem) async -> Bool? {
        guard item.bundle == IconRecipe.awakeBundle, item.pid > 1 else { return nil }
        let worker = Task.detached(priority: .utility) { () -> Bool? in
            guard let app = NSRunningApplication(processIdentifier: item.pid),
                  app.bundleIdentifier == IconRecipe.awakeBundle, !app.isTerminated else { return nil }
            let version = app.bundleURL.flatMap { Bundle(url: $0) }?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            // Absence of this helper isn't proof of inactivity if a future
            // version switches to a different sleep prevention mechanism.
            let detected = hasHelper(pid: item.pid)
            let helper = detected == false && version?.hasPrefix("1.6.") != true ? nil : detected
            var hint: String?
            if !Task.isCancelled && AXIsProcessTrusted() {
                let root = AXUIElementCreateApplication(item.pid)
                AXUIElementSetMessagingTimeout(root, 0.15)
                if let raw = MenuDiscovery.attribute(root, kAXExtrasMenuBarAttribute),
                   CFGetTypeID(raw) == AXUIElementGetTypeID() {
                    let bar = raw as! AXUIElement
                    AXUIElementSetMessagingTimeout(bar, 0.15)
                    let children = MenuDiscovery.children(bar)
                    if children.count == 1, let button = children.first, CFEqual(button, item.element) {
                        AXUIElementSetMessagingTimeout(button, 0.15)
                        hint = MenuDiscovery.attribute(button, kAXHelpAttribute) as? String
                    }
                }
            }
            guard !Task.isCancelled, !app.isTerminated else { return nil }
            return resolve(helper: helper, help: hint)
        }
        return await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
    }

    private static func hasHelper(pid: pid_t) -> Bool? {
        var children = [pid_t](repeating: 0, count: 32)
        errno = 0
        let count = children.withUnsafeMutableBytes { proc_listchildpids(pid, $0.baseAddress, Int32($0.count)) }
        guard count >= 0, count < children.count, count != 0 || errno == 0 else { return nil }
        var uncertain = false
        for child in children.prefix(Int(count)) where child > 1 {
            var path = [CChar](repeating: 0, count: 4096)
            guard proc_pidpath(child, &path, 4096) > 0 else { uncertain = true; continue }
            guard String(cString: path) == "/usr/bin/caffeinate" else { continue }
            var details = proc_bsdshortinfo()
            let length = Int32(MemoryLayout.size(ofValue: details))
            guard proc_pidinfo(child, PROC_PIDT_SHORTBSDINFO, 0, &details, length) == length,
                  details.pbsi_ppid == UInt32(pid) else { return nil }
            return true
        }
        return uncertain ? nil : false
    }
}
