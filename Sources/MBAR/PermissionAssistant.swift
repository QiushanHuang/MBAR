import AppKit
import ApplicationServices
import SwiftUI

enum PermissionPane {
    case accessibility, screenCapture

    var title: String { self == .accessibility ? "辅助功能" : "屏幕录制" }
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
    private var panel: NSPanel?
    private var watch: Task<Void, Never>?
    private var resetting = false
    private weak var owner: AppModel?

    func show(_ pane: PermissionPane, model: AppModel? = nil) {
        guard !resetting else { return }
        guard let target = PermissionTarget.current else {
            NSWorkspace.shared.open(pane.url)
            return
        }
        owner = model
        present(pane, target: target, resetSucceeded: nil)
    }

    func repair(model: AppModel) {
        guard !resetting, let target = PermissionTarget.current else { return }
        resetting = true
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "重置 MBAR 的辅助功能授权？"
        alert.informativeText = "仅清除当前用户对 MBAR 的辅助功能授权，所有同标识副本都会受影响。隐藏将暂停，图标分类和屏幕录制权限保留。接下来请在系统设置里重新允许。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "重置并打开设置").hasDestructiveAction = true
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
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self
        let opened = NSWorkspace.shared.open(pane.url)
        let guide = PermissionGuide(pane: pane, target: target, resetSucceeded: resetSucceeded, opened: opened,
                                    check: { [weak self] in self?.finishIfAllowed(pane) ?? false })
        let host = NSHostingView(rootView: guide)
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        if isNew, let frame = screen?.visibleFrame {
            panel.setFrameTopLeftPoint(CGPoint(x: max(frame.minX, frame.maxX - panel.frame.width - 18),
                                               y: min(frame.maxY, frame.midY + panel.frame.height / 2)))
        }
        panel.orderFrontRegardless()
        // Limit polling to this explicit, visible guide. Screen capture
        // preflight can be stale, so never use it to gate a real snapshot.
        guard !pane.allowed() else { return }
        watch = Task { [weak self] in
            for _ in 0..<90 {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard !Task.isCancelled, let self, self.panel?.isVisible == true else { return }
                if self.finishIfAllowed(pane) { return }
            }
        }
    }

    private func finishIfAllowed(_ pane: PermissionPane) -> Bool {
        guard pane.allowed() else { return false }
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
            Text(resetSucceeded == true ? "旧授权已重置，请重新添加 MBAR" : "把 MBAR 拖到授权列表")
                .font(.headline)
            if !opened {
                Text("请打开「系统设置 → 隐私与安全性 → \(pane.title)」。").foregroundStyle(.secondary)
            }
            if resetSucceeded == false {
                Label("未能重置。请选中旧的 MBAR，点减号移除后再添加。", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            ZStack {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: target.url.path))
                        .resizable().frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(target.url.lastPathComponent).fontWeight(.medium)
                        Text("拖到系统设置").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "hand.draw").font(.title2).foregroundStyle(Color.mbarAccent)
                }.padding(12)
                AppFileDrag(target: target)
            }
            .frame(height: 82)
            .background(Color.mbarAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .help(target.url.path)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("拖动 MBAR 应用到\(pane.title)列表")
            Text(pending
                 ? "尚未检测到授权。请打开 MBAR 的开关并确认，必要时退出并重新打开 MBAR。"
                 : "已有 MBAR 时直接打开开关并确认。若列表不接受拖放，点「＋」，再把上方图标拖入文件选择窗口。")
                .font(.callout).foregroundStyle(.secondary)
                .frame(minHeight: 54, alignment: .topLeading)
            HStack {
                Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([target.url]) }
                Spacer()
                Button("打开设置") { NSWorkspace.shared.open(pane.url) }
                Button("检查") { pending = !check() }.keyboardShortcut(.defaultAction)
            }.controlSize(.small)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(width: 332)
        .background(Color(nsColor: .windowBackgroundColor))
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
