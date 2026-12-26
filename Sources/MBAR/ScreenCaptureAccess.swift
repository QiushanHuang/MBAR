import AppKit
import ScreenCaptureKit

/// An explicit user capture asks ScreenCaptureKit itself. Passive resource discovery never calls this service.
@MainActor final class ScreenCaptureAccess: ObservableObject {
    enum State: Equatable { case idle, requesting, allowed, needsSettings, failed }
    static let shared = ScreenCaptureAccess()
    @Published private(set) var state: State = .idle
    private(set) var lastPreflight: Bool?
    private let preflight: () -> Bool
    private var generation = 0
    init(preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() }) { self.preflight = preflight }

    func perform<T>(_ operation: () async throws -> T) async throws -> T {
        generation += 1; let token = generation
        lastPreflight = preflight(); state = .requesting
        // Preflight is advisory: it can retain a negative value after consent changes.
        // ScreenCaptureKit handles consent for this explicit user request and returns the authoritative result.
        do {
            let result = try await operation()
            if token == generation { state = .allowed }
            return result
        } catch {
            if token == generation { recordFailure(error) }
            throw error
        }
    }
    func recordFailure(_ error: Error) {
        if error is CancellationError { state = .idle }
        else { state = Self.isPermissionDenied(error) ? .needsSettings : .failed }
    }
    static func isPermissionDenied(_ error: Error) -> Bool {
        var current = error as NSError
        for _ in 0..<8 {
            if current.domain == SCStreamErrorDomain && current.code == SCStreamError.Code.userDeclined.rawValue { return true }
            guard let underlying = current.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
            current = underlying
        }
        return false
    }
    func openSettings() {
        PermissionAssistant.shared.show(.screenCapture)
    }
}

/// An individual icon sheet or a batch owns a single permission request.
/// Passive refresh never creates this UI or switches to another application.
@MainActor final class CaptureGuideSession: ObservableObject {
    @Published private(set) var required = false
    private let id = UUID()
    private let present: (UUID) -> Void
    private let dismiss: (UUID) -> Void

    convenience init() {
        self.init(present: { PermissionAssistant.shared.show(.screenCapture, request: $0) },
                  dismiss: { PermissionAssistant.shared.dismissScreenGuide(for: $0) })
    }

    init(present: @escaping (UUID) -> Void, dismiss: @escaping (UUID) -> Void) {
        self.present = present
        self.dismiss = dismiss
    }

    @discardableResult func report(_ error: Error) -> Bool {
        guard !Task.isCancelled, !(error is CancellationError) else { return false }
        guard ScreenCaptureAccess.isPermissionDenied(error) else {
            finish()
            return false
        }
        if !required {
            required = true
            present(id)
        }
        return true
    }

    func reopen() {
        if required { present(id) }
    }

    func finish() {
        guard required else { return }
        required = false
        dismiss(id)
    }
}
