import AppKit
import ApplicationServices
import ScreenCaptureKit
import MBARCore

struct NativeIconPreview {
    let prepared: PreparedNativeIcon
    let identity: IconAppIdentity
    let pid: pid_t
    let capturedAt: Date
}
struct NativeIconBatch {
    var icons: [String: NativeIconBitmap] = [:]
    var failure: String?
    var foundPosition = false
}

@MainActor enum NativeIconCapture {
    static func prepareAccess() async throws {
        guard !CGPreflightScreenCaptureAccess() else { return }
        _ = try await ScreenCaptureAccess.shared.perform {
            try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        }
    }

    static func capture(_ item: MenuItem) async throws -> PreparedNativeIcon {
        func failure(_ text: String) -> NSError { NSError(domain: "MBAR.NativeIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
        guard AXIsProcessTrusted() else { throw failure(L("snapshot.allowAccessibilityToVerifyTheIcon")) }
        let discovery = MenuDiscovery()
        let batch = try await readVisible([item], discovery: discovery, preferredDisplay: nil, purpose: .snapshot)
        guard let prepared = batch.icons[item.id]?.snapshot() else {
            throw failure(batch.failure ?? L("snapshot.couldNotCaptureTheEntireIcon"))
        }
        return prepared
    }

    /// Called only by a manual action, after recording consent and before
    /// AppModel revokes the temporary bundle exemption. Live sampling never
    /// enters this path.
    static func requestedSnapshot(_ item: MenuItem, justRevealed: Bool, allowOverflow: Bool,
                                  validate: () throws -> Void, progress: (NativeReadStage) -> Void) async throws -> PreparedNativeIcon {
        let discovery = MenuDiscovery()
        func read(settle: Bool) async throws -> NativeIconBatch {
            try validate()
            if settle {
                progress(.locating)
                try await discovery.waitForSnapshotTarget(item)
            }
            try validate()
            progress(.capturing)
            let result = try await readVisible([item], discovery: discovery, preferredDisplay: nil, purpose: .snapshot)
            try validate()
            return result
        }
        return try await snapshotWithFallback(id: item.id, justRevealed: justRevealed, allowOverflow: allowOverflow,
                                              read: read, open: {
            try validate()
            progress(.expanding)
            return await discovery.openSnapshotOverflow(item, displays: displayOrder(preferred: nil))
        }, restore: { lease in
            progress(.restoring)
            return await discovery.closeSnapshotOverflow(lease)
        })
    }

    /// The retry decision is based on geometry, never a localized error message.
    static func snapshotWithFallback(id: String, justRevealed: Bool, allowOverflow: Bool,
                                     read: (Bool) async throws -> NativeIconBatch,
                                     open: () async throws -> SnapshotOverflow?,
                                     restore: (SnapshotOverflow) async -> Bool) async throws -> PreparedNativeIcon {
        func finish(_ batch: NativeIconBatch) throws -> PreparedNativeIcon {
            if let image = batch.icons[id]?.snapshot() { return image }
            guard batch.foundPosition else { throw NativeReadError.unavailable }
            throw NativeReadError.rejected(batch.failure ?? L("snapshot.couldNotCaptureTheEntireIcon"))
        }
        let direct = try await read(justRevealed)
        if direct.icons[id] != nil { return try finish(direct) }
        // A visible but moving or clipped icon calls for a second stable
        // sample. Expanding other items would only move the target again.
        if direct.foundPosition { return try finish(try await read(true)) }
        guard allowOverflow else { throw NativeReadError.unavailable }
        try Task.checkCancellation()
        guard let owned = try await open() else {
            // The item can appear between the first pass and the overflow check.
            return try finish(try await read(false))
        }
        return try await withOwnedOverflow(owned, restore: restore) {
            try finish(try await read(true))
        }
    }

    static func confirmHidden(timeout: TimeInterval = 2.2, absent: () async throws -> Bool) async throws {
        let end = ProcessInfo.processInfo.systemUptime + timeout
        var consecutive = 0
        repeat {
            try Task.checkCancellation()
            consecutive = try await absent() ? consecutive + 1 : 0
            if consecutive == 2 { return }
            try await Task.sleep(for: .milliseconds(75))
        } while ProcessInfo.processInfo.systemUptime < end
        throw NativeReadError.restore
    }

    static func withOwnedOverflow<T>(_ owned: SnapshotOverflow,
                                     restore: (SnapshotOverflow) async -> Bool,
                                     operation: () async throws -> T) async throws -> T {
        let result: Result<T, Error>
        do {
            try Task.checkCancellation()
            result = .success(try await operation())
        } catch { result = .failure(error) }
        guard await restore(owned) else { throw NativeReadError.overflowRestore }
        try Task.checkCancellation()
        return try result.get()
    }

    /// The primary display may have a dimmed menu bar. Recompute the
    /// application's active display every pass, including after a Space switch.
    static func displayOrder(preferred: CGRect?) -> [CGRect] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        let connected = ids.prefix(Int(count)).map { CGDisplayBounds($0) }
        let active = (NSScreen.main?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
            .map { CGDisplayBounds($0.uint32Value) }
        var result: [CGRect] = []
        for display in [active, preferred].compactMap({ $0 }) + connected
            where connected.contains(display) && !result.contains(display) {
            result.append(display)
        }
        return result
    }

    static func readVisible(_ items: [MenuItem], discovery: MenuDiscovery, preferredDisplay: CGRect?,
                            purpose: IconCapture.Purpose) async throws -> NativeIconBatch {
        try await acrossDisplays(items, displays: displayOrder(preferred: preferredDisplay)) { pending, display in
            try await sample(pending, frames: {
                await discovery.visibleFrames($0, display: display)
            }, capture: { await IconCapture().capture($0, purpose: purpose) })
        }
    }

    /// Never transfer a rectangle between screens. Each attempt verifies
    /// identity and geometry from scratch. Keep valid results and retry only
    /// missing or rejected crops, without relaxing the dimming threshold.
    static func acrossDisplays(_ items: [MenuItem], displays: [CGRect],
                               read: ([MenuItem], CGRect) async throws -> NativeIconBatch) async throws -> NativeIconBatch {
        var pending = items
        var combined = NativeIconBatch()
        var firstError: Error?
        for display in displays {
            try Task.checkCancellation()
            guard !pending.isEmpty else { break }
            do {
                let batch = try await read(pending, display)
                try Task.checkCancellation()
                for item in pending {
                    if let image = batch.icons[item.id] { combined.icons[item.id] = image }
                }
                if combined.failure == nil || (!combined.foundPosition && batch.foundPosition) {
                    combined.failure = batch.failure
                }
                combined.foundPosition = combined.foundPosition || batch.foundPosition
                pending.removeAll { combined.icons[$0.id] != nil }
            } catch {
                try Task.checkCancellation()
                if error is CancellationError || ScreenCaptureAccess.isPermissionDenied(error) { throw error }
                if firstError == nil { firstError = error }
            }
        }
        if !combined.icons.isEmpty { combined.failure = nil }
        else if let firstError { throw firstError }
        return combined
    }

    /// Snapshot an entire batch once. Accept each crop only if the same item occupied
    /// exactly the same rectangle in all three observations on the same display.
    static func sample(_ items: [MenuItem],
                       frames: ([MenuItem]) async -> [MenuItem],
                       capture: ([MenuItem]) async -> CapturedIcons) async throws -> NativeIconBatch {
        func unchanged(_ previous: [MenuItem], _ current: [MenuItem]) -> [MenuItem] {
            let byID = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
            return current.filter { item in
                guard let old = byID[item.id], let rect = old.frame else { return false }
                return item.pid == old.pid && item.frame == rect && CFEqual(item.element, old.element)
            }
        }
        guard !items.isEmpty else { return NativeIconBatch() }
        try Task.checkCancellation()
        let first = await frames(items)
        try Task.checkCancellation()
        guard !first.isEmpty else { return NativeIconBatch(failure: L("snapshot.theIconIsHiddenOrIts")) }
        try await Task.sleep(nanoseconds: 100_000_000)
        let stable = unchanged(first, await frames(first))
        try Task.checkCancellation()
        guard !stable.isEmpty else { return NativeIconBatch(failure: L("snapshot.theMenuBarIsStillMoving"), foundPosition: true) }
        let captured = await capture(stable)
        try Task.checkCancellation()
        if let error = captured.error { throw error }
        let final = unchanged(stable, await frames(stable))
        try Task.checkCancellation()
        guard !final.isEmpty else { return NativeIconBatch(failure: L("snapshot.theMenuBarChangedDuringCapture"), foundPosition: true) }
        let crops = final.compactMap { item -> (String, CGImage, CGSize)? in
            guard let image = captured.images[item.id],
                  let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            return (item.id, cg, image.size)
        }
        let result = try await validate(crops)
        return NativeIconBatch(icons: result, failure: result.isEmpty ? captured.failure ?? L("snapshot.theIconMayBeCoveredClipped") : nil, foundPosition: true)
    }

    // Leave NSImage on the main actor. The per-pixel work uses only immutable
    // CGImages and inherits cancellation from the owning refresh task.
    private nonisolated static func validate(_ crops: [(String, CGImage, CGSize)]) async throws -> [String: NativeIconBitmap] {
        var result: [String: NativeIconBitmap] = [:]
        for (id, image, size) in crops {
            try Task.checkCancellation()
            result[id] = NativeIconQuality.bitmap(image, sourcePointSize: size)
        }
        try Task.checkCancellation()
        return result
    }
}
