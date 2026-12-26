import AppKit
import MBARCore

/// Ask AppKit for a normal quit first. Only a quit that reached the
/// application delegate may start a replacement process.
@MainActor final class AppRelauncher {
    static let shared = AppRelauncher(terminate: { NSApp.terminate(nil) }, launch: { bundle in
        guard available else { throw CocoaError(.executableNotLoadable) }
        try launchChild(for: bundle)
    })

    static var available: Bool { PermissionTarget.current != nil }

    private struct Request {
        let id = UUID()
        let bundle: String
        let failure: (String) -> Void
    }

    private var pending: Request?
    private var launched = false
    private let terminate: () -> Void
    private let launch: (String) throws -> Void

    init(terminate: @escaping () -> Void, launch: @escaping (String) throws -> Void) {
        self.terminate = terminate
        self.launch = launch
    }

    func restart(iconBundle: String, failure: @escaping (String) -> Void) {
        guard pending == nil, !launched else { return }
        let request = Request(bundle: iconBundle, failure: failure)
        pending = request
        terminate()
        // A third-party panel or a nested modal editor can veto termination
        // before applicationShouldTerminate. Do not keep a stale restart queued.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.pending?.id == request.id else { return }
            self.pending = nil
            request.failure(L("restart.blocked"))
        }
    }

    func shouldTerminate() -> NSApplication.TerminateReply {
        // For macOS Quit & Reopen, macOS owns the relaunch.
        guard let request = pending else { return .terminateNow }
        pending = nil
        do {
            try launch(request.bundle)
            launched = true
            return .terminateNow
        } catch {
            request.failure(L("restart.failed", error.localizedDescription))
            return .terminateCancel
        }
    }

    static func launchChild(for iconBundle: String) throws {
        guard let executable = Bundle.main.executableURL else { throw CocoaError(.executableNotLoadable) }
        let process = Process()
        process.executableURL = executable
        // Fall back to reopening Settings for a nonstandard app identifier.
        // Always wait until the old app has released its menu bar state.
        let parent = ["--relaunch-parent", String(getpid())]
        let arguments = parent + ["--reopen-icon-settings", iconBundle]
        process.arguments = AppRelaunchRequest(arguments: arguments) == nil ? parent : arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
