import Foundation
import MBARCore

/// Absence matters. Removing a host override lets an all-host preference
/// take effect again, even when it differs from the system default.
struct MenuSpacingValues: Equatable, Codable, Sendable {
    var spacing: Int?
    var padding: Int?

    static func uniform(_ points: Int) -> Self { .init(spacing: points, padding: points) }
    func overlaying(_ fallback: Self) -> Self {
        .init(spacing: spacing ?? fallback.spacing, padding: padding ?? fallback.padding)
    }
}

struct MenuSpacingSnapshot: Equatable, Sendable {
    let host: MenuSpacingValues
    let inherited: MenuSpacingValues
    var effective: MenuSpacingValues { host.overlaying(inherited) }
    // Only used for the illustration when the user has no preference.
    var preview: Int { ShelfSpacing(effective.spacing ?? 16).value }
}

enum MenuSpacingError: String, LocalizedError {
    case invalid, conflict, unavailable, recovery, unconfirmed
    var errorDescription: String? {
        switch self {
        case .invalid: return L("spacing.invalid")
        case .conflict: return L("spacing.conflict")
        case .unavailable: return L("spacing.unavailable")
        case .recovery: return L("spacing.recovery")
        case .unconfirmed: return L("spacing.unconfirmed")
        }
    }
}

protocol MenuSpacingBackend: Sendable {
    func read() throws -> MenuSpacingSnapshot
    func write(_ values: MenuSpacingValues) throws
}

/// Read and write only the current user's current-host keys. Do not restart
/// applications, edit menu positions or touch another Mac's preferences.
struct HostSpacingPreferences: MenuSpacingBackend {
    static let spacingKey = "NSStatusItemSpacing"
    static let paddingKey = "NSStatusItemSelectionPadding"
    private let domain: String

    init(domain: String = kCFPreferencesAnyApplication as String) {
        self.domain = domain
    }

    func read() throws -> MenuSpacingSnapshot {
        func values(_ host: CFString) throws -> MenuSpacingValues {
            guard CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, host) else {
                throw MenuSpacingError.unavailable
            }
            func number(_ key: String) throws -> Int? {
                guard let entry = CFPreferencesCopyValue(key as CFString, domain as CFString, kCFPreferencesCurrentUser, host)
                else { return nil }
                guard CFGetTypeID(entry) == CFNumberGetTypeID(), let value = entry as? Int else {
                    throw MenuSpacingError.invalid
                }
                return value
            }
            return try MenuSpacingValues(spacing: number(Self.spacingKey), padding: number(Self.paddingKey))
        }
        return try MenuSpacingSnapshot(host: values(kCFPreferencesCurrentHost), inherited: values(kCFPreferencesAnyHost))
    }

    func write(_ values: MenuSpacingValues) throws {
        let keys = [Self.spacingKey: values.spacing, Self.paddingKey: values.padding]
        let updates = keys.compactMapValues { $0 }
        let removals = keys.keys.filter { updates[$0] == nil }
        CFPreferencesSetMultiple(updates as CFDictionary, removals as CFArray, domain as CFString,
                                 kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        guard CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        else { throw MenuSpacingError.unconfirmed }
    }
}

actor MenuBarSpacingService {
    struct Status: Sendable {
        let snapshot: MenuSpacingSnapshot
        let original: MenuSpacingValues?
    }

    private struct Undo: Codable {
        let original: MenuSpacingValues
        let before: MenuSpacingValues
        let target: MenuSpacingValues

        // A crash between the two preference writes may leave a mixed pair.
        // Never claim a value introduced by a different tool.
        func covers(_ current: MenuSpacingValues) -> Bool {
            (current.spacing == before.spacing || current.spacing == target.spacing)
                && (current.padding == before.padding || current.padding == target.padding)
        }
    }

    private let record: URL
    private let backend: any MenuSpacingBackend

    init(record: URL, backend: any MenuSpacingBackend = HostSpacingPreferences()) {
        self.record = record
        self.backend = backend
    }

    func status() throws -> Status {
        let value = try backend.read()
        guard FileManager.default.fileExists(atPath: record.path) else { return .init(snapshot: value, original: nil) }
        guard let data = try? Data(contentsOf: record),
              let undo = try? PropertyListDecoder().decode(Undo.self, from: data) else { throw MenuSpacingError.recovery }
        let original = undo.covers(value.host) && value.host != undo.original ? undo.original : nil
        return .init(snapshot: value, original: original)
    }

    /// Called only after the user confirms Apply or Restore in the editor.
    func apply(_ points: Int?, expected: MenuSpacingSnapshot) throws -> Status {
        let current = try status()
        guard current.snapshot == expected else { throw MenuSpacingError.conflict }
        let next: MenuSpacingValues
        if let points {
            guard ShelfSpacing.range.contains(points) else { throw MenuSpacingError.invalid }
            next = .uniform(points)
        } else {
            guard let original = current.original else { throw MenuSpacingError.conflict }
            next = original
        }
        guard next != expected.host else { return current }
        let original = current.original ?? expected.host
        func save(before: MenuSpacingValues) throws {
            do {
                try FileManager.default.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
                let undo = Undo(original: original, before: before, target: next)
                try PropertyListEncoder().encode(undo).write(to: record, options: .atomic)
            } catch { throw MenuSpacingError.recovery }
        }
        try save(before: expected.host)
        guard try backend.read() == expected else { throw MenuSpacingError.conflict }
        do {
            try backend.write(next)
            guard try backend.read().host == next else { throw MenuSpacingError.unconfirmed }
        } catch {
            // The pre-written record remains usable for partial writes, too.
            if let observed = try? backend.read(), observed.host != expected.host,
               Undo(original: original, before: expected.host, target: next).covers(observed.host) {
                try? backend.write(expected.host)
            }
            throw MenuSpacingError.unconfirmed
        }
        // Narrow recovery to the actual applied value after a verified write.
        try save(before: next)
        return try status()
    }
}
