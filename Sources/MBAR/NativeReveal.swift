import AppKit
import MBARCore

/// One user-initiated capture may temporarily exempt a single application.
/// Revoke that exemption before returning a preview, even if capture failed.
@MainActor final class NativeReveal {
    private var session: UUID?
    private var changeVisibility: ((String?) -> Void)?
    private(set) var bundle: String?

    static func canFill(state: IconSourceState, category: ItemCategory, single: Bool, hasOverride: Bool) -> Bool {
        category == .automatic && single && !hasOverride && [.missing, .needsSelection, .failed].contains(state)
    }

    func cancel() {
        let restore = changeVisibility
        session = nil
        bundle = nil
        changeVisibility = nil
        restore?(nil)
    }

    func read<T>(bundle: String, change: @escaping (String?) -> Void, operation: () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        guard session == nil else { throw NativeReadError.busy }
        let id = UUID()
        session = id
        self.bundle = bundle
        changeVisibility = change
        defer { if session == id { cancel() } }
        change(bundle)
        guard session == id else { throw CancellationError() }
        let value = try await withTaskCancellationHandler {
            try await operation()
        } onCancel: {
            // ScreenCaptureKit may still be returning a frame when the user
            // cancels. Release the exemption without waiting for that frame.
            Task { @MainActor [weak self] in
                if self?.session == id { self?.cancel() }
            }
        }
        try Task.checkCancellation()
        guard session == id else { throw CancellationError() }
        return value
    }
}

enum NativeReadError: LocalizedError {
    case busy, changed, unsettled, restore
    var errorDescription: String? {
        switch self {
        case .busy: return "请等待菜单关闭或当前布局操作完成。"
        case .changed: return "应用或图标位置已变化，请刷新后再试。"
        case .unsettled: return "菜单栏未能稳定显示这个图标，已取消读取。"
        case .restore: return "无法确认隐藏状态已恢复。请在设置中检查，或选择“显示全部图标”后重新启用隐藏。"
        }
    }
}
