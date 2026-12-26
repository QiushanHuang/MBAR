import AppKit
import MBARCore
import SwiftUI
import XCTest
@testable import MBAR

final class IconDrawingTests: XCTestCase {
    private let square = "draw:fill M 2 2 L 22 2 L 22 22 L 2 22 Z"
    private let dot = "draw:fill M 8 8 L 16 8 L 16 16 L 8 16 Z"

    func testExistingRecipesStayPortableAndRejectBrokenLayers() throws {
        let legacy = #"{"version":1,"off":"star","on":"star.fill","weight":"regular","state":"hover","motion":"none","trigger":"hover","seconds":1.6}"#
        let value = try IconRecipe.parse(legacy, bundle: "test")
        XCTAssertNil(value.offOverlay)
        XCTAssertFalse(value.json.contains("Overlay"))
        var recipe = value
        recipe.offOverlay = dot
        recipe.offOverlayColor = "#F04D68"
        recipe.onOverlay = square
        recipe.onOverlayColor = "#acf"
        XCTAssertEqual(try IconRecipe.parse(recipe.json, bundle: "test"), recipe)
        XCTAssertTrue(recipe.prompt(brief: "", bundle: "test", original: false).contains(recipe.json))
        for broken in ["file:/tmp/unsafe", "star", "source", "draw:stroke M 0 0 L 22 25", "draw:stroke M 0 0 L NaN 7"] {
            recipe.offOverlay = broken
            XCTAssertThrowsError(try IconRecipe.parse(recipe.json, bundle: "test"))
        }
        recipe.offOverlay = nil
        XCTAssertThrowsError(try recipe.validate(bundle: "test"))
        recipe.offOverlayColor = nil
        recipe.onOverlayColor = "#ghijkl"
        XCTAssertThrowsError(try recipe.validate(bundle: "test"))
        let expanded = dot + String(repeating: "\n", count: 2900)
        let oversized = IconRecipe(off: expanded, on: expanded, offOverlay: expanded)
        XCTAssertThrowsError(try oversized.validate(bundle: "test"))
    }

    func testUndoRedoPreservesBothStatesOriginalSourceAndMotion() throws {
        let value = IconRecipe(off: "source", on: "star.fill", state: .hover, motion: .pulse, trigger: .active,
                               offOverlay: dot, offOverlayColor: "#09c")
        var editing = IconDrawing(recipe: value, active: true)
        try editing.replace(square, in: .artwork)
        try editing.replace(dot, in: .overlay)
        editing.setOverlayColor("#F24368")
        let result = editing.recipe
        XCTAssertEqual(result.on, square)
        XCTAssertEqual(result.onOverlay, dot)
        XCTAssertEqual(result.onOverlayColor, "#F24368")
        XCTAssertEqual(result.off, "source")
        XCTAssertEqual(result.offOverlay, value.offOverlay)
        XCTAssertEqual(result.offOverlayColor, value.offOverlayColor)
        XCTAssertTrue(result.usesSource)
        XCTAssertEqual(result.motion, .pulse)
        XCTAssertEqual(result.trigger, .active)
        try editing.replace(nil, in: .overlay)
        XCTAssertNil(editing.recipe.onOverlayColor)
        editing.undo()
        XCTAssertEqual(editing.recipe, result)
        editing.undo()
        editing.undo()
        editing.undo()
        XCTAssertEqual(editing.recipe, value)
        XCTAssertFalse(editing.canUndo)
        editing.redo()
        XCTAssertEqual(editing.recipe.on, square)
        try editing.replace(nil, in: .artwork)
        XCTAssertEqual(editing.recipe, value)
        XCTAssertFalse(editing.canRedo)
    }

    @MainActor func testPenShapesAndStampsStayInsideBoundsEvenAtCorners() throws {
        _ = NSApplication.shared
        let points = [CGPoint(x: 20, y: 23), CGPoint(x: 0, y: 0)]
        for tool in IconDrawing.Tool.allCases {
            let mark = try XCTUnwrap(IconDrawing.mark(tool: tool, points: points, size: 18))
            let path = "draw:" + mark
            let shape = try XCTUnwrap(IconRecipe.paths(path).first)
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 24, height: 24).contains(shape.path.boundingBox))
            XCTAssertNotNil(WorkshopArtwork.image(path, weight: .regular, source: nil))
        }
        let dense = (0..<4000).map { CGPoint(x: CGFloat($0 % 24), y: CGFloat($0 % 13)) }
        let curve = try XCTUnwrap(IconDrawing.mark(tool: .pen, points: dense))
        XCTAssertEqual(try IconRecipe.paths("draw:" + curve).count, 1)
        let straight = (0...200).map { CGPoint(x: 1 + CGFloat($0) / 10, y: 11) }
        XCTAssertLessThan(try XCTUnwrap(IconDrawing.mark(tool: .pen, points: straight)).utf8.count, 32)
        XCTAssertNil(IconDrawing.mark(tool: .line, points: [.zero]))
        XCTAssertNil(IconDrawing.mark(tool: .pen, points: [CGPoint(x: CGFloat.nan, y: 0)]))
        let blank = IconRecipe(off: "star", on: "star.fill", offOverlay: "draw:fill M 0 0 L 5 5")
        XCTAssertThrowsError(try WorkshopArtwork.validate(blank, bundle: "test", source: nil))
    }

    func testLayerOverflowLeavesDraftAndUndoHistoryIntact() throws {
        var drawing = IconDrawing(recipe: .init(), active: false)
        let mark = "stroke M 1 1 L 3 3"
        for _ in 0..<16 { try drawing.append(mark, in: .overlay) }
        let before = drawing.recipe
        XCTAssertThrowsError(try drawing.append(mark, in: .overlay))
        XCTAssertThrowsError(try drawing.replace("draw:stroke M 1 1 L 4 31", in: .artwork))
        XCTAssertEqual(drawing.recipe, before)
        drawing.undo()
        XCTAssertEqual(try IconRecipe.paths(XCTUnwrap(drawing.recipe.offOverlay)).count, 15)
        XCTAssertEqual(drawing.recipe.off, "source")
        XCTAssertNil(drawing.recipe.onOverlay)
        XCTAssertEqual(try IconRecipe.parse(before.json, bundle: "test"), before)
    }

    @MainActor func testOverlayColorAndStateInStaticAndAdaptiveArtwork() throws {
        _ = NSApplication.shared
        let recipe = IconRecipe(off: square, on: square, state: .press,
                                offOverlay: dot, onOverlay: dot, offOverlayColor: "#F00", onOverlayColor: "#00F")
        var glass = try XCTUnwrap(ShelfAppearancePreset.builtIns.first(where: { $0.id == "quiet-glass" })?.appearance)
        glass.monochrome = true
        XCTAssertTrue(glass.samplesBackground)
        let paper = ShelfAppearance(material: .color, tint: .white, intensity: 0, opacity: 1, iconTreatment: .darkInk)
        for theme in [paper, glass] {
            for active in [false, true] {
                // Compare colors in the same renderer and display profile.
                // Wide-gamut displays can map even pure sRGB red to nonzero green.
                let view = HStack(spacing: 0) {
                    WorkshopGlyph(recipe: recipe, active: active, hovered: false, source: nil,
                                  appearance: theme, style: .init()).frame(width: 24, height: 24)
                    Color(.sRGB, red: active ? 0 : 1, green: 0, blue: active ? 1 : 0)
                        .frame(width: 24, height: 24)
                }.environment(\.colorScheme, .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
                let center = try XCTUnwrap(bitmap.colorAt(x: 24, y: 24)?.usingColorSpace(.sRGB))
                let reference = try XCTUnwrap(bitmap.colorAt(x: 72, y: 24)?.usingColorSpace(.sRGB))
                XCTAssertEqual(center.redComponent, reference.redComponent, accuracy: 0.01)
                XCTAssertEqual(center.greenComponent, reference.greenComponent, accuracy: 0.01)
                XCTAssertEqual(center.blueComponent, reference.blueComponent, accuracy: 0.01)
                XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: 10, y: 24)).alphaComponent, 0.95)
            }
        }
    }

    @MainActor func testSavedDrawingRestoresWithoutFlatteningSymbols() throws {
        _ = NSApplication.shared
        let domain = "MBAR.DrawingTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(domain)
        defer { defaults.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: directory) }
        let original = IconRecipe.coffee(bundle: "sample")
        var drawing = IconDrawing(recipe: original, active: false)
        try drawing.replace(dot, in: .overlay)
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        try model.saveRecipe(drawing.recipe, bundle: "sample")
        let restored = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults)
        let recipe = try XCTUnwrap(restored.iconRecipes["sample"])
        XCTAssertEqual(recipe, drawing.recipe)
        XCTAssertEqual(recipe.off, original.off)
        XCTAssertEqual(recipe.on, original.on)
        XCTAssertEqual(recipe.offOverlay, dot)
        XCTAssertNil(recipe.onOverlay)
    }
}
