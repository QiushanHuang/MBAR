import AppKit
import MBARCore
import XCTest
@testable import MBAR

final class LocalizationTests: XCTestCase {
    func testLanguageResolution() {
        XCTAssertEqual(AppLanguage.systemChoice(["fr-FR", "zh-Hans-CN", "en-US"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.systemChoice(["zh_TW"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.systemChoice(["en-GB", "zh"]), .english)
        XCTAssertEqual(AppLanguage.systemChoice(["fr"]), .english)
        XCTAssertEqual(AppLanguage.systemChoice([]), .english)
    }

    func testCatalogsMatchIncludingFormatArgumentsAndSourceReferences() throws {
        let en = AppLanguage.english.catalog
        let zh = AppLanguage.simplifiedChinese.catalog
        XCTAssertGreaterThan(en.count, 600)
        XCTAssertEqual(Set(en.keys), Set(zh.keys))
        let placeholder = try NSRegularExpression(pattern: #"%[0-9]+\$@"#)
        func arguments(_ string: String) -> [String] {
            let s = string as NSString
            return placeholder.matches(in: string, range: .init(location: 0, length: s.length))
                .map { s.substring(with: $0.range) }.sorted()
        }
        for (key, english) in en {
            let chinese = try XCTUnwrap(zh[key], key)
            XCTAssertFalse(english.isEmpty || chinese.isEmpty, key)
            XCTAssertEqual(arguments(english), arguments(chinese), key)
        }
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources")
        let expression = try NSRegularExpression(pattern: #"\bL\("([^"]+)"\s*[,)]"#)
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var keys = Set(ShelfAppearancePreset.builtIns.map { "preset." + $0.id })
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let source = text as NSString
            for match in expression.matches(in: text, range: .init(location: 0, length: source.length)) {
                keys.insert(source.substring(with: match.range(at: 1)))
            }
        }
        XCTAssertGreaterThan(keys.count, 500)
        XCTAssertEqual(keys.subtracting(en.keys).sorted(), [])
    }

    @MainActor func testSwitchPersistsWithoutRenamingUserDataOrMachineFields() throws {
        let originalLanguage = AppLanguage.current
        let id = "local.test.MBAR.locale." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let model = AppModel(iconLibrary: IconLibrary(directory: dir), defaults: defaults,
                             isAccessibilityTrusted: { true })
        defer {
            originalLanguage.activate()
            model.iconLibrary.shutdown()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: dir)
        }
        let coffee = IconRecipe.coffee(bundle: IconRecipe.awakeBundle)
        let brief = "100% · %@ · \n{共享}"
        let custom = ShelfAppearancePresetFixture.named("My 蓝色 100%")
        model.selectLanguage(.english)
        XCTAssertEqual(SettingsPane.shelf.title, "Shelf")
        XCTAssertEqual(L("common.close"), "Close")
        XCTAssertEqual(L("studio.off"), "Off")
        let prompt = coffee.prompt(brief: brief, bundle: IconRecipe.awakeBundle, original: false)
        XCTAssertTrue(prompt.contains(brief))
        XCTAssertTrue(prompt.contains(coffee.json))
        let toolNames = IconStudioServer.tools.compactMap { $0["name"] as? String }
        let description = IconStudioServer.tools.first?["description"] as? String
        let shelf = try XCTUnwrap(ShelfAppearancePreset.builtIns.first { $0.id == "quiet-glass" })
        XCTAssertEqual(shelf.displayName, "Quiet Glass")
        model.error = L("hiding.failed")
        model.selectLanguage(.simplifiedChinese)
        XCTAssertEqual(SettingsPane.shelf.title, "下拉栏")
        XCTAssertEqual(model.error, L("hiding.failed"))
        XCTAssertEqual(AppLanguage.preference(in: defaults), .simplifiedChinese)
        XCTAssertEqual(shelf.displayName, "静透")
        XCTAssertEqual(custom?.displayName, "My 蓝色 100%")
        XCTAssertEqual(IconStudioServer.tools.compactMap { $0["name"] as? String }, toolNames)
        XCTAssertNotEqual(IconStudioServer.tools.first?["description"] as? String, description)
        let translated = coffee.prompt(brief: brief, bundle: IconRecipe.awakeBundle, original: false)
        XCTAssertNotEqual(prompt, translated)
        XCTAssertTrue(translated.contains(brief))
        XCTAssertTrue(translated.contains(coffee.json))
        for example in IconStudioServer.examples { XCTAssertNotNil(AppLanguage.current.catalog["example." + example]) }
        model.selectLanguage(.system)
        XCTAssertNil(defaults.object(forKey: AppLanguage.preferenceKey))
        XCTAssertEqual(AppLanguage.current, AppLanguage.system.resolved)
    }
}

private enum ShelfAppearancePresetFixture {
    static func named(_ name: String) -> ShelfAppearancePreset? {
        var settings = ShelfAppearancePreferences()
        _ = settings.save(named: name)
        return settings.customPresets.first
    }
}
