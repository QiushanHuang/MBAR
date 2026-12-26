import AppKit
import MBARCore
import SwiftUI

/// Library entries are portable recipes. "source" always means the target app's
/// saved image. The library never copies app artwork, paths or live status.
@MainActor final class IconStudioLibrary: ObservableObject {
    struct Entry: Identifiable, Equatable, Codable {
        let id: UUID
        var name: String
        var recipe: IconRecipe
    }

    static let defaultsKey = "shelfIconLibraryV1"
    private let defaults: UserDefaults
    @Published private(set) var entries: [Entry]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        // One damaged record must not prevent opening or updating the rest.
        let records = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        entries = records.compactMap { key, value in
            guard let data = value as? Data,
                  let entry = try? JSONDecoder().decode(Entry.self, from: data),
                  entry.id.uuidString == key, Self.cleanName(entry.name) != nil,
                  (try? entry.recipe.validate(bundle: IconRecipe.awakeBundle)) != nil else { return nil }
            return entry
        }.sorted(by: Self.ordered)
    }

    private static func ordered(_ first: Entry, _ second: Entry) -> Bool {
        first.name.localizedStandardCompare(second.name) == .orderedAscending
    }

    private static func cleanName(_ name: String) -> String? {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 40, value.utf8.count <= 512,
              value.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return value
    }

    func validatedName(_ name: String, excluding id: UUID? = nil) throws -> String {
        guard let value = Self.cleanName(name) else { throw IconRecipe.Invalid(L("library.invalidName")) }
        guard !entries.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(value) == .orderedSame })
        else { throw IconRecipe.Invalid(L("library.duplicateName")) }
        return value
    }

    func suggestedName(for name: String) -> String {
        let trimmed = String(name.prefix(32))
        let base = (trimmed.utf8.count <= 480 ? Self.cleanName(trimmed) : nil) ?? L("library.newIcon")
        var suggestion = base
        var n = 2
        while (try? validatedName(suggestion)) == nil {
            suggestion = "\(base) \(n)"
            n += 1
        }
        return suggestion
    }

    @discardableResult
    func save(_ recipe: IconRecipe, bundle: String, source: NSImage?, named name: String) throws -> Entry {
        let title = try validatedName(name)
        try WorkshopArtwork.validate(recipe, bundle: bundle, source: source)
        let entry = Entry(id: UUID(), name: title, recipe: recipe)
        try store(entry)
        return entry
    }

    func rename(_ entry: Entry, to name: String) throws {
        var updated = try current(entry)
        updated.name = try validatedName(name, excluding: entry.id)
        try store(updated)
    }

    func replace(_ entry: Entry, with recipe: IconRecipe, bundle: String, source: NSImage?) throws {
        var updated = try current(entry)
        try WorkshopArtwork.validate(recipe, bundle: bundle, source: source)
        updated.recipe = recipe
        try store(updated)
    }

    func remove(_ entry: Entry) throws {
        let current = try current(entry)
        var records = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        records.removeValue(forKey: current.id.uuidString)
        defaults.set(records, forKey: Self.defaultsKey)
        entries.removeAll { $0.id == current.id }
    }

    private func current(_ entry: Entry) throws -> Entry {
        guard entries.contains(entry) else { throw IconRecipe.Invalid(L("library.changed")) }
        return entry
    }

    private func store(_ entry: Entry) throws {
        var records = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        records[entry.id.uuidString] = try JSONEncoder().encode(entry)
        defaults.set(records, forKey: Self.defaultsKey)
        entries = (entries.filter { $0.id != entry.id } + [entry]).sorted(by: Self.ordered)
    }
}

struct IconStudioPreset: Identifiable {
    let id: String
    let title: String
    let recipe: IconRecipe

    init(_ title: String, _ recipe: IconRecipe) {
        self.id = recipe.off
        self.title = title
        self.recipe = recipe
    }

    static func all(bundle: String) -> [Self] {
        [
            .init(L("studio.coffee"), .coffee(bundle: bundle)),
            .init(L("studio.fan"), .init(off: "fanblades", on: "fanblades.fill", state: .hover, motion: .spin)),
            .init(L("studio.moon"), .init(off: "moon", on: "moon.stars.fill", state: .press, motion: .swing, trigger: .active, seconds: 0.9)),
            .init(L("studio.heart"), .init(off: "heart", on: "heart.fill", onColor: "#F04D68", state: .toggle, motion: .pulse, trigger: .active)),
            .init(L("library.sun"), .init(off: "sun.max", on: "sun.max.fill", onColor: "#E28C14", state: .hover, weight: .light, motion: .spin, seconds: 6)),
            .init(L("library.bell"), .init(off: "bell", on: "bell.fill", state: .press, motion: .swing, trigger: .active, seconds: 0.55)),
            .init(L("library.cloud"), .init(off: "cloud", on: "cloud.fill", onColor: "#398AE7", state: .hover, motion: .bob, seconds: 2.6)),
            .init(L("library.lock"), .init(off: "lock.open", on: "lock.fill", state: .toggle)),
            .init(L("library.music"), .init(off: "music.note", on: "music.note.list", state: .hover, motion: .bob, seconds: 0.85)),
            .init(L("library.bolt"), .init(off: "bolt", on: "bolt.fill", onColor: "#DB8710", state: .press, weight: .bold, motion: .pulse, trigger: .active, seconds: 0.65)),
            .init(L("library.star"), .init(off: "star", on: "star.fill", onColor: "#D88A1C", state: .toggle, motion: .swing)),
            .init(L("library.leaf"), .init(off: "leaf", on: "leaf.fill", onColor: "#168969", state: .hover, motion: .swing, seconds: 2.4)),
            .init(L("library.camera"), .init(off: "camera", on: "camera.fill", state: .press, motion: .pulse, trigger: .active, seconds: 0.6)),
            .init(L("library.mic"), .init(off: "mic.slash", on: "mic.fill", onColor: "#D93851", state: .toggle)),
            .init(L("library.plane"), .init(off: "paperplane", on: "paperplane.fill", state: .hover, motion: .bob, seconds: 1.3)),
            .init(L("library.shield"), .init(off: "shield", on: "checkmark.shield.fill", onColor: "#168969", state: .toggle, weight: .bold)),
            .init(L("library.folder"), .init(off: "folder", on: "folder.fill", state: .hover)),
            .init(L("library.peaks"), .init(off: "mountain.2", on: "mountain.2", state: .still, weight: .light))
        ]
    }
}
