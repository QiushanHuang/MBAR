import AppKit
import MBARCore

enum NativeReadIntent { case individual, batch }

enum NativeReadStage {
    case checking, revealing, locating, expanding, capturing, restoring

    var title: String {
        switch self {
        case .checking: return L("read.checking")
        case .revealing: return L("read.revealing")
        case .locating: return L("read.locating")
        case .expanding: return L("read.expanding")
        case .capturing: return L("read.capturing")
        case .restoring: return L("read.restoring")
        }
    }
}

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
    case busy, changed, unsettled, restore, unavailable, overflowRestore
    case rejected(String)
    var errorDescription: String? {
        switch self {
        case .rejected(let reason): return reason
        case .unavailable: return L("read.unavailable")
        case .overflowRestore: return L("read.overflowRestore")
        case .busy: return L("reveal.waitForTheMenuToClose")
        case .changed: return L("reveal.theAppOrIconPositionChanged")
        case .unsettled: return L("reveal.captureCanceledBecauseTheIconDid")
        case .restore: return L("reveal.couldNotConfirmThatHidingResumed")
        }
    }
}
