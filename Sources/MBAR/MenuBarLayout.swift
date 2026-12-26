import Foundation
import MBARCore

enum ShelfOrder: String, CaseIterable {
    case name, system, custom

    var title: String {
        switch self {
        case .name: return L("order.name")
        case .system: return L("order.system")
        case .custom: return L("order.custom")
        }
    }
}

enum LayoutError: LocalizedError, Equatable {
    case invalid, conflict, unavailable, ambiguous, unconfirmed, noBackup

    var errorDescription: String? {
        switch self {
        case .invalid: return L("ordering.couldNotReadTheSystemS")
        case .conflict: return L("ordering.systemPositionsHaveChangedReloadAnd")
        case .unavailable: return L("ordering.canTAccessTheMenuBar")
        case .ambiguous: return L("ordering.someItemsDonTHaveA")
        case .unconfirmed: return L("ordering.couldNotConfirmTheUpdateReload")
        case .noBackup: return L("ordering.thereIsNoSavedPositionBackup")
        }
    }
}

/// macOS stores distances from the trailing edge. Clock is at zero.
/// Only single, unshared status slots can be mapped safely by bundle.
struct MenuBarLayout: Equatable, Sendable {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist")
    static let key = "TrailingItemPreferredPositions"
    let positions: [String: Double]
    private let slots: [String: String]
    let orderedBundles: [String]

    init(positions: [String: Double]) throws {
        guard !positions.isEmpty, positions.values.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw LayoutError.invalid
        }
        let counts = Dictionary(grouping: positions.values, by: { $0 }).mapValues(\.count)
        var byBundle: [String: [String]] = [:]
        for key in positions.keys where key.hasPrefix("status:") {
            let parts = key.split(separator: ":", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count == 4, !parts[1].isEmpty else { continue }
            byBundle[String(parts[1]), default: []].append(key)
        }
        var unique: [String: String] = [:]
        for (bundle, keys) in byBundle where keys.count == 1 {
            let key = keys[0]
            guard MenuPolicy.canHide(bundle, own: "local.qiushan.MBAR"),
                  key.hasPrefix("status:\(bundle)::"), !key.hasSuffix("::"),
                  let distance = positions[key], counts[distance] == 1 else { continue }
            unique[bundle] = key
        }
        self.positions = positions
        slots = unique
        let distances = unique.compactMapValues { positions[$0] }
        orderedBundles = distances.sorted { $0.value > $1.value }.map(\.key)
    }

    static func decode(_ data: Data) throws -> Self {
        struct Document: Decodable { let TrailingItemPreferredPositions: [String: Double] }
        guard data.count <= 2_097_152, let doc = try? PropertyListDecoder().decode(Document.self, from: data) else {
            throw LayoutError.invalid
        }
        return try Self(positions: doc.TrailingItemPreferredPositions)
    }

    static func read(_ url: URL) throws -> Self {
        guard let data = try? Data(contentsOf: url) else { throw LayoutError.unavailable }
        return try decode(data)
    }

    func reordering(_ bundles: [String]) throws -> Self {
        let keys = bundles.compactMap { slots[$0] }
        guard keys.count == bundles.count, Set(keys).count == bundles.count else { throw LayoutError.ambiguous }
        var result = positions
        let distances = keys.compactMap { positions[$0] }.sorted(by: >)
        for (key, distance) in zip(keys, distances) { result[key] = distance }
        return try Self(positions: result)
    }

    func permits(_ keys: Set<String>) -> Bool { keys.isSubset(of: Set(slots.values)) }
}

/// Only an explicit Apply or Restore in the layout editor enters this actor.
/// Keep one recovery record across relaunches, covering just the affected keys.
actor MenuBarLayoutService {
    private let url: URL
    let backup: URL
    private struct Undo: Codable {
        let before: [String: Double]
        let after: [String: Double]
    }

    init(url: URL, backup: URL) {
        self.url = url
        self.backup = backup
    }

    func apply(_ bundles: [String], expected: MenuBarLayout) throws -> MenuBarLayout {
        let updated = try expected.reordering(bundles)
        let before = expected.positions.filter { updated.positions[$0.key] != $0.value }
        guard !before.isEmpty else { return try checkedRead(expected) }
        let after = updated.positions.filter { before[$0.key] != nil }
        _ = try checkedRead(expected)
        let undo = Undo(before: before, after: after)
        try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
        let previous = try? Data(contentsOf: backup)
        try PropertyListEncoder().encode(undo).write(to: backup, options: .atomic)
        do {
            return try commit(updated, expected: expected)
        } catch {
            if let previous, (try? MenuBarLayout.read(url)) == expected {
                try previous.write(to: backup, options: .atomic)
            }
            throw error
        }
    }

    func restore() throws -> MenuBarLayout {
        guard let data = try? Data(contentsOf: backup),
              let undo = try? PropertyListDecoder().decode(Undo.self, from: data),
              !undo.before.isEmpty, undo.before.keys == undo.after.keys,
              undo.before.values.sorted() == undo.after.values.sorted() else { throw LayoutError.noBackup }
        let current = try MenuBarLayout.read(url)
        guard current.permits(Set(undo.before.keys)) else { throw LayoutError.ambiguous }
        if undo.before.allSatisfy({ current.positions[$0.key] == $0.value }) { return try checkedRead(current) }
        guard undo.after.allSatisfy({ current.positions[$0.key] == $0.value }) else { throw LayoutError.conflict }
        let restored = try MenuBarLayout(positions: current.positions.merging(undo.before) { _, old in old })
        return try commit(restored, expected: current)
    }

    private func checkedRead(_ expected: MenuBarLayout) throws -> MenuBarLayout {
        let live = try MenuBarLayout.decode(defaults("export", ["-"]))
        guard live == expected, try MenuBarLayout.read(url) == expected else { throw LayoutError.conflict }
        return live
    }

    private func commit(_ updated: MenuBarLayout, expected: MenuBarLayout) throws -> MenuBarLayout {
        let xml = try PropertyListSerialization.data(fromPropertyList: updated.positions, format: .xml, options: 0)
        guard xml.count < 128 * 1024 else { throw LayoutError.invalid }
        _ = try checkedRead(expected)
        _ = try defaults("write", [MenuBarLayout.key, String(decoding: xml, as: UTF8.self)])
        // cfprefsd may acknowledge a write before its file has been flushed.
        for _ in 0..<10 {
            if (try? checkedRead(updated)) != nil { return updated }
            Thread.sleep(forTimeInterval: 0.06)
        }
        throw LayoutError.unconfirmed
    }

    private func defaults(_ command: String, _ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = [command, url.deletingPathExtension().path] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let result = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw LayoutError.unavailable }
        return result
    }
}
