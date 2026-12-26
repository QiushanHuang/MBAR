import MBARCore
import AppKit
import ApplicationServices
import SwiftUI

enum PermissionPane {
    case accessibility, screenCapture

    var title: String { self == .accessibility ? L("permissions.accessibility") : L("permissions.screenRecording") }
    var url: URL {
        let key = self == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(key)")!
    }

    func allowed() -> Bool {
        self == .accessibility ? AXIsProcessTrusted() : CGPreflightScreenCaptureAccess()
    }
}

/// Only the running MBAR bundle can be offered for dragging. Never pick
/// another installation from Launch Services or reset an entire service.
struct PermissionTarget: Equatable {
    static let identifier = "local.qiushan.MBAR"
    let url: URL

    init?(identifier: String?, url: URL) {
        guard identifier == Self.identifier, url.isFileURL, url.pathExtension == "app" else { return nil }
        self.url = url.standardizedFileURL
    }

    static var current: Self? {
        let bundle = Bundle.main
        guard let target = Self(identifier: bundle.bundleIdentifier, url: bundle.bundleURL),
              FileManager.default.isExecutableFile(atPath: target.url.appendingPathComponent("Contents/MacOS/MBAR").path)
        else { return nil }
        return target
    }

    var resetArguments: [String] { ["reset", "Accessibility", Self.identifier] }

    func resetAccessibility() async -> Bool {
        guard self == Self.current else { return false }
        return await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            process.arguments = resetArguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return false }
            process.waitUntilExit()
            return process.terminationReason == .exit && process.terminationStatus == 0
        }.value
    }
}

@MainActor final class PermissionAssistant: NSObject, NSWindowDelegate {
    static let shared = PermissionAssistant()
    private(set) var panel: NSPanel?
    private var watch: Task<Void, Never>?
    private var resetting = false
    private weak var owner: AppModel?
    private var screenRequest: UUID?
    private let currentTarget: () -> PermissionTarget?
    private let openSettings: (URL) -> Bool
    private let isAllowed: (PermissionPane) -> Bool

    override convenience init() {
        self.init(target: { PermissionTarget.current }, open: { NSWorkspace.shared.open($0) }, allowed: { $0.allowed() })
    }

    init(target: @escaping () -> PermissionTarget?, open: @escaping (URL) -> Bool,
         allowed: @escaping (PermissionPane) -> Bool) {
        currentTarget = target
        openSettings = open
        isAllowed = allowed
        super.init()
    }

    func dismissScreenGuide(for request: UUID) {
        guard screenRequest == request else { return }
        panel?.close()
    }

    func show(_ pane: PermissionPane, model: AppModel? = nil, request: UUID? = nil) {
        guard !resetting else { return }
        guard let target = currentTarget() else {
            _ = openSettings(pane.url)
            return
        }
        owner = model
        screenRequest = pane == .screenCapture ? request : nil
        present(pane, target: target, resetSucceeded: nil)
    }

    func repair(model: AppModel) {
        guard !resetting, let target = PermissionTarget.current else { return }
        resetting = true
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("permissions.resetAccessibilityForMBAR")
        alert.informativeText = L("permissions.thisClearsOnlyTheCurrentUser")
        alert.addButton(withTitle: L("common.cancel"))
        alert.addButton(withTitle: L("permissions.resetAndOpenSettings")).hasDestructiveAction = true
        alert.window.level = .floating
        guard alert.runModal() == .alertSecondButtonReturn else { resetting = false; return }
        panel?.close()
        owner = model
        if model.hideRequested { model.restoreAll() }
        Task {
            let success = await target.resetAccessibility()
            self.resetting = false
            model.checkPermissions()
            self.present(.accessibility, target: target, resetSucceeded: success)
        }
    }

    private func present(_ pane: PermissionPane, target: PermissionTarget, resetSucceeded: Bool?) {
        watch?.cancel()
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main
        let panel = self.panel ?? NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .utilityWindow],
                                          backing: .buffered, defer: false)
        let isNew = self.panel == nil
        self.panel = panel
        panel.title = "MBAR · " + pane.title
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        // A file drag must start even while an icon picker or batch sheet is open.
        panel.worksWhenModal = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self
        let opened = openSettings(pane.url)
        let guide = PermissionGuide(pane: pane, target: target, resetSucceeded: resetSucceeded, opened: opened,
                                    check: { [weak self] in self?.finishIfAllowed(pane) ?? false })
        let host = NSHostingView(rootView: guide)
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        if isNew || panel.screen != screen, let frame = screen?.visibleFrame {
            panel.setFrameTopLeftPoint(CGPoint(x: max(frame.minX, frame.maxX - panel.frame.width - 18),
                                               y: min(frame.maxY, frame.midY + panel.frame.height / 2)))
        }
        panel.orderFrontRegardless()
        // Limit polling to this explicit, visible guide. Screen capture
        // preflight can be stale, so never use it to gate a real snapshot.
        guard !isAllowed(pane) else { return }
        watch = Task { [weak self] in
            for _ in 0..<90 {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard !Task.isCancelled, let self, self.panel?.isVisible == true else { return }
                if self.finishIfAllowed(pane) { return }
            }
        }
    }

    func refreshLanguage() {
        guard let panel, let host = panel.contentView as? NSHostingView<PermissionGuide> else { return }
        let guide = host.rootView
        let anchor = NSPoint(x: panel.frame.maxX, y: panel.frame.maxY)
        panel.title = "MBAR · " + guide.pane.title
        let updated = NSHostingView(rootView: guide)
        panel.contentView = updated
        panel.setContentSize(updated.fittingSize)
        panel.setFrameTopLeftPoint(.init(x: anchor.x - panel.frame.width, y: anchor.y))
    }

    private func finishIfAllowed(_ pane: PermissionPane) -> Bool {
        guard isAllowed(pane) else { return false }
        let model = owner
        panel?.close()
        if pane == .accessibility { model?.refreshContents() }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        watch?.cancel()
        watch = nil
        panel = nil
        owner = nil
        screenRequest = nil
    }
}

struct PermissionGuide: View {
    let pane: PermissionPane
    let target: PermissionTarget
    let resetSucceeded: Bool?
    let opened: Bool
    let check: () -> Bool
    @State private var pending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(pane == .screenCapture ? L("recording.guideTitle") :
                    resetSucceeded == true ? L("permissions.accessResetAddMBARAgain") : L("permissions.dragMBARToThePermissionsList"))
                .font(.headline)
            if !opened {
                Text(L("permissions.openSystemSettingsPrivacySecurity0", pane.title)).foregroundStyle(.secondary)
            }
            if resetSucceeded == false {
                Label(L("permissions.resetFailedSelectTheOldMBAR"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            PermissionFileCard(pane: pane, target: target)
            Text(pending
                 ? L("permissions.accessNotDetectedYetEnableMBAR")
                 : pane == .screenCapture ? L("recording.instructions") : L("permissions.ifMBARIsListedTurnIt"))
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 54, alignment: .topLeading)
            HStack {
                Button(L("permissions.showInFinder")) { NSWorkspace.shared.activateFileViewerSelecting([target.url]) }
                Spacer()
                Button(L("permissions.openSettings")) { NSWorkspace.shared.open(pane.url) }
                Button(L("permissions.check")) { pending = !check() }.keyboardShortcut(.defaultAction)
            }.controlSize(.small)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(width: AppLanguage.current == .english ? 382 : 332)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// Both the floating guide and the inline recovery row drag the exact
/// running app. There is no dependency on a Finder selection or the clipboard.
struct PermissionFileCard: View {
    let pane: PermissionPane
    let target: PermissionTarget
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 9 : 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: target.url.path))
                .resizable().frame(width: compact ? 36 : 54, height: compact ? 36 : 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(target.url.lastPathComponent).fontWeight(.medium)
                Text(pane == .screenCapture ? L("recording.dragToList") : L("permissions.dragToSystemSettings"))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Image(systemName: "hand.draw").font(.title2).foregroundStyle(Color.mbarAccent)
        }
        .padding(compact ? 8 : 12)
        .frame(maxWidth: .infinity, minHeight: compact ? 52 : 82)
        .background(Color.mbarAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: compact ? 9 : 12))
        .overlay { AppFileDrag(target: target) }
        .help(target.url.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("permissions.dragMBARToThe0List", pane.title))
    }
}

/// Use a real file URL on the drag pasteboard. Never advertise move/delete.
struct AppFileDrag: NSViewRepresentable {
    let target: PermissionTarget
    func makeNSView(context: Context) -> Source { Source(frame: .zero) }
    func updateNSView(_ view: Source, context: Context) { view.target = target }

    final class Source: NSView, NSDraggingSource {
        var target: PermissionTarget?
        private var start: NSPoint?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
        override func mouseUp(with event: NSEvent) { start = nil }
        override func mouseDragged(with event: NSEvent) {
            guard let start, let target,
                  hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3 else { return }
            self.start = nil
            let item = NSDraggingItem(pasteboardWriter: target.url as NSURL)
            let point = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(CGRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48),
                                  contents: NSWorkspace.shared.icon(forFile: target.url.path))
            beginDraggingSession(with: [item], event: event, source: self)
        }
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            [.copy, .link, .generic]
        }
    }
}
