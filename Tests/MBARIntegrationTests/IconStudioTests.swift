import AppKit
import MBARCore
import XCTest
@testable import MBAR

final class IconStudioTests: XCTestCase {
    @MainActor func testShortScreensReserveSpaceForThePreviewAndButtons() {
        XCTAssertEqual(IconWorkshop.editorHeight(available: 800, hasNotice: true), 294)
        XCTAssertEqual(IconWorkshop.editorHeight(available: 600, hasNotice: false), 256)
        XCTAssertEqual(IconWorkshop.editorHeight(available: 600, hasNotice: true), 190)
        XCTAssertGreaterThan(IconWorkshop.editorHeight(available: 480, hasNotice: true), 0)
    }

    @MainActor func testPresetsCanRenderBothStatesAndRoundTrip() throws {
        _ = NSApplication.shared
        for bundle in ["example.other", IconRecipe.awakeBundle] {
            let presets = IconStudioPreset.all(bundle: bundle)
            XCTAssertEqual(presets.count, 18)
            XCTAssertEqual(Set(presets.map(\.id)).count, presets.count)
            XCTAssertEqual(Set(presets.map(\.title)).count, presets.count)
            XCTAssertEqual(Set(presets.map(\.recipe.motion)), Set(IconRecipe.Motion.allCases))
            for preset in presets {
                let recipe = preset.recipe
                try WorkshopArtwork.validate(recipe, bundle: bundle, source: nil)
                XCTAssertEqual(try IconRecipe.parse(recipe.json, bundle: bundle), recipe)
                XCTAssertFalse(recipe.usesSource)
                XCTAssertNotNil(WorkshopArtwork.image(recipe.off, weight: recipe.weight, source: nil))
                XCTAssertNotNil(WorkshopArtwork.image(recipe.on, weight: recipe.weight, source: nil))
                XCTAssertEqual(recipe.effect(active: true, hovered: true, reduced: true), .none)
            }
            XCTAssertEqual(presets.first?.recipe.state, bundle == IconRecipe.awakeBundle ? .keepAwake : .toggle)
        }
    }

    @MainActor func testLibraryStoresArtworkWithoutApplyingOrSharingTheTargetImage() throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let model = AppModel(iconLibrary: IconLibrary(directory: tmp), defaults: defaults)
        defer {
            model.iconLibrary.shutdown()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: tmp)
        }
        let bundle = "example.cup"
        let live = IconRecipe.coffee(bundle: bundle)
        try model.saveRecipe(live, bundle: bundle)
        let library = model.workshopLibrary
        let mark = "draw:fill M 15 2 L 21 2 L 21 8 L 15 8 Z"
        let art = IconRecipe(off: "draw:stroke M 2 18 L 10 3 L 22 18 Z", on: "bell.fill", state: .toggle,
                             motion: .swing, offOverlay: mark, onOverlay: mark, offOverlayColor: "#555", onOverlayColor: "#BD2762")
        let saved = try library.save(art, bundle: bundle, source: nil, named: "  Sunrise 晨光  ")
        XCTAssertEqual(saved.name, "Sunrise 晨光")
        XCTAssertEqual(IconStudioLibrary(defaults: defaults).entries, [saved])
        XCTAssertEqual(library.suggestedName(for: saved.name), "Sunrise 晨光 2")
        XCTAssertThrowsError(try library.save(live, bundle: bundle, source: nil, named: "sunRISE 晨光"))
        for invalid in ["", "  ", "line\nbreak", String(repeating: "a", count: 41)] {
            XCTAssertThrowsError(try library.rename(saved, to: invalid))
        }
        XCTAssertThrowsError(try library.replace(saved, with: .init(), bundle: bundle, source: nil))
        XCTAssertThrowsError(try library.replace(saved, with: .coffee(bundle: IconRecipe.awakeBundle), bundle: bundle, source: nil))
        XCTAssertEqual(library.entries, [saved])
        try library.rename(saved, to: "Evening")
        let renamed = try XCTUnwrap(library.entries.first)
        XCTAssertEqual(renamed.recipe, art)
        XCTAssertEqual(renamed.id, saved.id)
        XCTAssertThrowsError(try library.remove(saved), "A stale confirmation cannot delete an updated entry.")
        let artUsingSource = IconRecipe(state: .hover, onOverlay: mark)
        let source = NSImage(size: CGSize(width: 21, height: 21))
        try library.replace(renamed, with: artUsingSource, bundle: bundle, source: source)
        let updated = try XCTUnwrap(IconStudioLibrary(defaults: defaults).entries.first)
        XCTAssertEqual(updated.name, "Evening")
        XCTAssertEqual(updated.recipe, artUsingSource)
        XCTAssertThrowsError(try WorkshopArtwork.validate(updated.recipe, bundle: "missing.source", source: nil))
        try library.remove(updated)
        XCTAssertTrue(IconStudioLibrary(defaults: defaults).entries.isEmpty)
        XCTAssertEqual(model.iconRecipes[bundle], live)
    }

    @MainActor func testUnreadableEntryStaysIntactWhenSavingAnother() throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bytes = Data("unreadable".utf8)
        let key = IconStudioLibrary.defaultsKey
        defaults.set(["old": bytes], forKey: key)
        let library = IconStudioLibrary(defaults: defaults)
        XCTAssertTrue(library.entries.isEmpty)
        let saved = try library.save(.coffee(bundle: "test"), bundle: "test", source: nil, named: "Morning")
        XCTAssertEqual(IconStudioLibrary(defaults: defaults).entries, [saved])
        try library.remove(saved)
        XCTAssertEqual(defaults.dictionary(forKey: key)?["old"] as? Data, bytes)
    }

    @MainActor func testAllTemplatesMatchInBothLanguagesAndPreserveCustomSubjects() throws {
        _ = NSApplication.shared
        let old = AppLanguage.current
        defer { old.activate() }
        for language in [AppLanguage.english, .simplifiedChinese] {
            language.activate()
            for template in IconStudioTemplate.allCases {
                let text = template.brief(subject: template.subject, weight: .bold, tint: .sea)
                XCTAssertTrue(text.contains(ShelfTint.sea.hex))
                XCTAssertFalse(text.contains("library."))
                XCTAssertLessThanOrEqual(text.count, 600)
                let recipe = try IconRecipe().matching(text, bundle: "test")
                try WorkshopArtwork.validate(recipe, bundle: "test", source: NSImage(size: .init(width: 18, height: 18)))
                XCTAssertEqual(recipe.weight, .bold, text)
                XCTAssertEqual(recipe.onColor, ShelfTint.sea.hex, text)
                switch template {
                case .fill:
                    XCTAssertEqual(recipe.off, "cup.and.saucer")
                    XCTAssertEqual(recipe.state, .toggle)
                    XCTAssertEqual(recipe.motion, .bob)
                    XCTAssertEqual(recipe.trigger, .hover)
                    XCTAssertEqual(try IconRecipe().matching(text, bundle: IconRecipe.awakeBundle).state, .keepAwake)
                case .spin:
                    XCTAssertEqual(recipe.off, "fanblades")
                    XCTAssertEqual(recipe.motion, .spin)
                    XCTAssertEqual(recipe.state, .hover)
                    XCTAssertEqual(recipe.trigger, .hover)
                    XCTAssertEqual(recipe.seconds, 3)
                case .press:
                    XCTAssertEqual(recipe.state, .press)
                    XCTAssertEqual(recipe.motion, .swing)
                    XCTAssertEqual(recipe.trigger, .active)
                case .pulse:
                    XCTAssertEqual(recipe.state, .toggle)
                    XCTAssertEqual(recipe.motion, .pulse)
                    XCTAssertEqual(recipe.trigger, .active)
                case .still:
                    XCTAssertEqual(recipe.state, .still)
                    XCTAssertEqual(recipe.motion, .none)
                    XCTAssertEqual(recipe.offColor, ShelfTint.sea.hex)
                case .badge:
                    XCTAssertEqual(recipe.state, .toggle)
                    XCTAssertNotNil(recipe.onOverlay)
                    XCTAssertNil(recipe.offOverlay)
                case .vector:
                    XCTAssertTrue(recipe.off.hasPrefix("draw:"))
                    XCTAssertEqual(recipe.state, .still)
                case .source:
                    XCTAssertTrue(recipe.usesSource)
                    XCTAssertEqual(recipe.motion, .pulse)
                    XCTAssertEqual(recipe.trigger, .always)
                }
                let changed = template.brief(subject: "star ★ 100%", weight: .regular, tint: nil)
                if template != .source { XCTAssertTrue(changed.contains("star ★ 100%")) }
                XCTAssertFalse(changed.contains("%1$@"))
            }
        }
    }

    func testEnglishInflectionsAndWordBoundaries() throws {
        let sample = try IconRecipe().matching("A thin coffee cup that fills black when active and bounces on hover", bundle: IconRecipe.awakeBundle)
        XCTAssertEqual(sample.motion, .bob)
        XCTAssertEqual(sample.state, .keepAwake)
        XCTAssertEqual(sample.onColor, "#000000")
        XCTAssertNil(sample.offColor)
        for word in ["rotates", "rotating", "spins", "spinning"] {
            let result = try IconRecipe().matching("Shared fan \(word) slowly when online", bundle: "other")
            XCTAssertEqual(result.motion, .spin)
            XCTAssertEqual(result.seconds, 3)
            XCTAssertNil(result.onColor)
            XCTAssertNotEqual(result.state, .toggle)
        }
        let mixed = try IconRecipe().matching("红点bell悬停", bundle: "other")
        XCTAssertEqual(mixed.off, "bell")
        XCTAssertNil(mixed.onColor)
        XCTAssertNotNil(mixed.onOverlay)
        XCTAssertEqual(try IconRecipe().matching("moon swings while pressed", bundle: "other").trigger, .active)
        XCTAssertEqual(try IconRecipe().matching("heart pulsES when on", bundle: "other").motion, .pulse)
        XCTAssertThrowsError(try IconRecipe().matching("shared compressed hoveringboard", bundle: "other"))
        XCTAssertThrowsError(try IconRecipe(motion: .spin, trigger: .hover).matching("shared", bundle: "other"))
    }

    @MainActor func testEmbeddedSkillExamplesAndMCPContractAgree() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("skills/mbar-icon-studio")
        let names = try FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("examples"), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }
        XCTAssertEqual(Set(names), Set(IconStudioServer.examples))
        let tools = IconStudioServer.tools.compactMap { $0["name"] as? String }
        XCTAssertEqual(Set(tools), ["mbar_icon_example", "mbar_icon_prompt", "mbar_icon_preview"])
        for file in ["SKILL.md", "SKILL.zh-Hans.md"] {
            let skill = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
            for name in names { XCTAssertTrue(skill.contains(name + ".json"), file) }
            for key in ["onOverlay", "offOverlay", "onOverlayColor", "offOverlayColor"] { XCTAssertTrue(skill.contains(key), file) }
            for tool in tools { XCTAssertTrue(skill.contains(tool), file) }
        }
    }
}
