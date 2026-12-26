import AppKit
import MBARCore
import SwiftUI
import XCTest
@testable import MBAR

final class IconWorkshopTests: XCTestCase {
    func testOfflineMatchingAndPortablePrompt() throws {
        let cup = try IconRecipe().matching("细线咖啡杯，开启时变黑，鼠标移入时轻跳", bundle: IconRecipe.awakeBundle)
        XCTAssertEqual(cup.off, "cup.and.saucer")
        XCTAssertEqual(cup.on, "cup.and.saucer.fill")
        XCTAssertEqual(cup.state, .keepAwake)
        XCTAssertEqual(cup.weight, .light)
        XCTAssertEqual(cup.motion, .bob)
        XCTAssertEqual(cup.trigger, .hover)
        XCTAssertNil(cup.offColor)
        XCTAssertEqual(cup.onColor, "#000000")
        let rotor = try IconRecipe().matching("风扇悬停慢速旋转", bundle: "test")
        XCTAssertEqual(rotor.motion, .spin)
        XCTAssertEqual(rotor.seconds, 3)
        XCTAssertEqual(rotor.trigger, .hover)
        XCTAssertThrowsError(try IconRecipe().matching("unrecognized", bundle: "test"))
        let prompt = rotor.prompt(brief: "blue", bundle: "private.example", original: true)
        XCTAssertTrue(prompt.contains(rotor.json))
        XCTAssertFalse(prompt.contains("private.example"))
    }

    @MainActor func testLocalMCPDoesNotExecuteOrApplyRequests() throws {
        _ = NSApplication.shared
        typealias Payload = [String: Any]
        @MainActor func request(_ method: String, _ params: Payload = [:]) throws -> Payload {
            let data = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "method": method, "params": params, "id": 42] as Payload)
            return try XCTUnwrap(IconStudioServer.handle(String(decoding: data, as: UTF8.self)))
        }
        XCTAssertNil(IconStudioServer.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#))
        XCTAssertNotNil(try request("tools/call", ["name": "apply", "arguments": Payload()])["error"])
        let recipe = IconRecipe(off: "star", on: "star.fill", state: .toggle, motion: .spin)
        let valid = try request("tools/call", ["name": "mbar_icon_preview", "arguments": ["recipe": recipe.json]])
        let payload = try XCTUnwrap(valid["result"] as? Payload)
        let content = try XCTUnwrap(payload["content"] as? [Payload])
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content.last?["mimeType"] as? String, "image/png")
        let invalid = try request("tools/call", ["name": "mbar_icon_preview", "arguments": ["recipe": "file:///private"]])
        XCTAssertEqual((invalid["result"] as? Payload)?["isError"] as? Bool, true)
    }

    func testStateAndMotionAreIndependent() throws {
        var recipe = IconRecipe.coffee(bundle: IconRecipe.awakeBundle)
        XCTAssertNil(recipe.isOn(hover: true, pressed: true, toggled: true, awake: nil))
        XCTAssertEqual(recipe.isOn(hover: true, pressed: true, toggled: true, awake: false), false)
        XCTAssertEqual(recipe.isOn(hover: false, pressed: false, toggled: false, awake: true), true)
        XCTAssertThrowsError(try recipe.validate(bundle: "test.other"))
        recipe.state = .press
        XCTAssertEqual(recipe.isOn(hover: true, pressed: false, toggled: true, awake: true), false)
        XCTAssertEqual(recipe.isOn(hover: false, pressed: true, toggled: false, awake: nil), true)
        recipe.state = .hover
        XCTAssertEqual(recipe.isOn(hover: true, pressed: false, toggled: false, awake: nil), true)
        for motion in IconRecipe.Motion.allCases {
            recipe.motion = motion
            XCTAssertEqual(recipe.effect(active: true, hovered: true, reduced: true), .none)
            XCTAssertEqual(recipe.effect(active: true, hovered: false, reduced: false), .none)
            XCTAssertEqual(recipe.effect(active: false, hovered: true, reduced: false), motion)
        }
    }

    func testKeepingAwakeSignalsReferToTheNextAction() {
        XCTAssertEqual(KeepingAwakeStatus.resolve(helper: nil, help: "Click to allow sleep\nRight click to show menu"), true)
        XCTAssertEqual(KeepingAwakeStatus.resolve(helper: nil, help: "点按以防止进入睡眠模式 右击以显示菜单"), false)
        XCTAssertNil(KeepingAwakeStatus.resolve(helper: false, help: "Click to allow sleep"))
        XCTAssertNil(KeepingAwakeStatus.resolve(helper: nil, help: "coffee"))
        XCTAssertEqual(KeepingAwakeStatus.resolve(helper: true, help: nil), true)
    }

    func testBoundedDeclarativeInputs() throws {
        let valid = IconRecipe(off: "draw:stroke M 2 8 Q 8 2 18 8 C 22 9 18 19 3 19 Z", on: "heart.fill")
        let fence = String(repeating: "\u{60}", count: 3)
        XCTAssertEqual(try IconRecipe.parse(fence + "json\n" + valid.json + "\n" + fence, bundle: "test"), valid)
        for invalid in ["file:///private", "https://example.org", "draw:fill M 1 1 L 1 25", "draw:stroke M 2 4 L NaN 2", "draw:stroke M 2 4 Q 9", "draw:stroke M 2 4 L 5 5 |", "draw:fill M 2 3 S 4 4", "draw:fill M 0 0 L 0 0"] {
            XCTAssertThrowsError(try IconRecipe(off: invalid).validate(bundle: "test"), invalid)
        }
        XCTAssertThrowsError(try IconRecipe(seconds: 0).validate(bundle: "test"))
        XCTAssertThrowsError(try IconRecipe(onColor: "#zzzzzz").validate(bundle: "test"))
        XCTAssertThrowsError(try IconRecipe.parse(valid.json.replacingOccurrences(of: "{", with: "{\"run\":true,"), bundle: "test"))
        XCTAssertThrowsError(try IconRecipe.parse(String(repeating: " ", count: 17000) + valid.json, bundle: "test"))
    }

    @MainActor func testBundledExamplesAndInvalidSymbols() throws {
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("skills/mbar-icon-studio/examples")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        XCTAssertGreaterThanOrEqual(files.count, 5)
        for file in files {
            let bundle = file.lastPathComponent == "awake-cup.json" ? IconRecipe.awakeBundle : "test.other"
            let recipe = try IconRecipe.parse(String(contentsOf: file, encoding: .utf8), bundle: bundle)
            try WorkshopArtwork.validate(recipe, bundle: bundle, source: nil)
            let icon = try XCTUnwrap(WorkshopArtwork.image(recipe.off, weight: recipe.weight, source: nil))
            XCTAssertTrue(icon.isTemplate)
            XCTAssertTrue(WorkshopArtwork.image(recipe.off, weight: recipe.weight, source: nil) === icon)
            if recipe.state == .keepAwake {
                let active = try XCTUnwrap(WorkshopArtwork.image(recipe.on, weight: recipe.weight, source: nil))
                XCTAssertNotEqual(active.tiffRepresentation, icon.tiffRepresentation)
            }
        }
        XCTAssertThrowsError(try WorkshopArtwork.validate(.init(off: "not.an.actual.system.symbol", on: "star"), bundle: "test", source: nil))
        XCTAssertThrowsError(try WorkshopArtwork.validate(.init(), bundle: "test", source: nil))
        XCTAssertThrowsError(try WorkshopArtwork.validate(.init(off: "draw:fill M 2 2 L 6 6", on: "star"), bundle: "test", source: nil))
    }

    @MainActor func testRecipeRoundTripAndSuccessfulPrimaryActionsOnly() throws {
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer { defaults.removePersistentDomain(forName: id); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(iconLibrary: IconLibrary(directory: dir), defaults: defaults)
        let item = MenuItem(id: "test", bundle: "test.other", name: "Test", title: "", pid: getpid(),
                            element: AXUIElementCreateApplication(getpid()), frame: nil)
        model.items = [item]
        let source = NSImage(size: .init(width: 66,height: 18))
        model.previews[item.id] = source
        let recipe = IconRecipe.coffee(bundle: item.bundle)
        try model.saveRecipe(recipe, bundle: item.bundle)
        XCTAssertEqual(model.shelfGlyphSize(for: item).width, 18)
        XCTAssertFalse(model.shelfLiveEligible(item))
        model.recordRecipeClick(item, right: true, success: true, expected: recipe)
        model.recordRecipeClick(item, right: false, success: false, expected: recipe)
        XCTAssertFalse(model.isLocallyOn(item))
        model.recordRecipeClick(item, right: false, success: true, expected: recipe)
        XCTAssertTrue(model.isLocallyOn(item))
        XCTAssertThrowsError(try model.saveRecipe(.init(off: "file:/bad"), bundle: item.bundle))
        let next = AppModel(iconLibrary: IconLibrary(directory: dir), defaults: defaults)
        XCTAssertEqual(next.iconRecipes[item.bundle], recipe)
        XCTAssertFalse(next.isLocallyOn(item))
        model.items = []
        XCTAssertFalse(model.isLocallyOn(item))
        try model.saveRecipe(nil, bundle: item.bundle)
        XCTAssertTrue(model.shelfImage(for: item) === source)
        XCTAssertEqual(model.shelfGlyphSize(for: item).width, 66)
    }
}
