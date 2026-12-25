import AppKit
import MBARCore
import SwiftUI
import XCTest
@testable import MBAR

final class ShelfPaletteTests: XCTestCase {
    @MainActor func testIndividualOriginalAndCustomColorsOverrideMonochromeAndLeaveOtherItemsAlone() throws {
        let source = square(.init(srgbRed: 1, green: 0, blue: 0, alpha: 1), template: false)
        var theme = ShelfAppearancePreset.builtIns[0].appearance
        theme.iconTreatment = .lightInk
        theme.monochrome = true
        let styles: [ShelfItemStyle] = [.init(mode: .original), .init(mode: .custom, tint: .init(red: 0, green: 1, blue: 0)), .init()]
        let drawing = HStack(spacing: 0) {
            ForEach(styles.indices, id: \.self) { n in
                ShelfItemGlyph(image: source, appearance: theme, style: styles[n], preserveOriginal: true)
                    .frame(width: 20, height: 20)
            }
        }.shelfInkSurface(theme).background(Color.black)
        let renderer = ImageRenderer(content: drawing)
        renderer.scale = 1
        let cg = try XCTUnwrap(renderer.cgImage)
        let raster = try XCTUnwrap(CGContext(data: nil, width: 60, height: 20, bitsPerComponent: 8, bytesPerRow: 240,
                                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        raster.draw(cg, in: .init(x: 0, y: 0, width: 60, height: 20))
        let bytes = try XCTUnwrap(raster.data).assumingMemoryBound(to: UInt8.self)
        let samples = [10, 30, 50].map { x -> [UInt8] in
            let start = (10 * 60 + x) * 4
            return [bytes[start], bytes[start + 1], bytes[start + 2]]
        }
        XCTAssertEqual(samples, [[255, 0, 0], [0, 255, 0], [255, 255, 255]])
    }

    @MainActor private func swatch(_ image: NSImage, _ appearance: ShelfAppearance,
                                   preserve: Bool = false) throws -> NSColor {
        let drawing = ShelfGlyph(image: image, onClearGlass: appearance.material.usesGlassForeground,
                                 treatment: appearance.iconTreatment, preservesOriginalInk: preserve)
            .frame(width: 20, height: 20)
            .shelfInkSurface(appearance)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: drawing)
        renderer.scale = 2
        // Do not round-trip through the display's calibrated NSColor space.
        // Convert a single center pixel explicitly into an sRGB target.
        let bitmap = try XCTUnwrap(renderer.cgImage)
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        context.draw(bitmap, in: CGRect(x: -20, y: -20, width: 40, height: 40))
        let pixel = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return NSColor(srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                       blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }

    @MainActor private func square(_ color: NSColor, template: Bool) -> NSImage {
        let image = NSImage(size: CGSize(width: 20, height: 20), flipped: false) { rect in
            color.setFill()
            rect.insetBy(dx: 3, dy: 3).fill()
            return true
        }
        image.isTemplate = template
        return image
    }

    @MainActor func testCustomInkWorksOnEveryMaterialAndDoesNotRewriteOriginals() throws {
        _ = NSApplication.shared
        let template = square(.black, template: true)
        let original = square(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), template: false)
        var a = ShelfAppearancePreset.builtIns[0].appearance
        a.iconTreatment = .custom
        a.iconTint = try XCTUnwrap(ShelfTint(hex: "#56E4AC"))
        for material in ShelfMaterial.allCases {
            a.material = material
            a.monochrome = false
            let tint = try swatch(template, a)
            XCTAssertEqual(tint.redComponent, a.iconTint.red, accuracy: 0.025, material.rawValue)
            XCTAssertEqual(tint.greenComponent, a.iconTint.green, accuracy: 0.025)
            XCTAssertEqual(tint.blueComponent, a.iconTint.blue, accuracy: 0.025)
            let preserved = try swatch(original, a, preserve: true)
            XCTAssertGreaterThan(preserved.redComponent, 0.97)
            XCTAssertLessThan(preserved.greenComponent, 0.03)
            a.monochrome = true
            let unified = try swatch(original, a, preserve: true)
            XCTAssertEqual(unified.redComponent, tint.redComponent, accuracy: 0.025)
            XCTAssertEqual(unified.greenComponent, tint.greenComponent, accuracy: 0.025)
            XCTAssertFalse(original.isTemplate)
        }
        XCTAssertTrue(ShelfGlyph.monochromeImage(original) === ShelfGlyph.monochromeImage(original))
    }

    @MainActor func testIconAndMaterialOpacityRemainIndependent() throws {
        _ = NSApplication.shared
        guard !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else { throw XCTSkip("High contrast forces solid ink.") }
        var a = ShelfAppearancePreset.builtIns[0].appearance
        a.material = .color
        a.iconTreatment = .lightInk
        let icon = square(.black, template: true)
        a.iconOpacity = 0.5
        let middle = try swatch(icon, a)
        XCTAssertEqual(middle.redComponent, 0.5, accuracy: 0.04)
        a.backgroundOpacity = 0
        XCTAssertEqual(try swatch(icon, a).redComponent, middle.redComponent, accuracy: 0.04)
        a.iconOpacity = 1
        XCTAssertGreaterThan(try swatch(icon, a).redComponent, 0.97)
    }

    @MainActor func testCustomGradientBorderRadiusAndResetShareTheBackdropWithoutReplacingTheHost() throws {
        _ = NSApplication.shared
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
              !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else { throw XCTSkip("Requires transparency.") }
        var a = try XCTUnwrap(ShelfAppearancePreset.builtIns.first { $0.id == "dusk" }).appearance
        a.cornerRadius = 8
        a.backgroundOpacity = 0.6
        a.borderOpacity = 0.35
        let content = NSView()
        let backdrop = ShelfBackdrop(frame: CGRect(x: 0, y: 0, width: 250, height: 36),
                                     configuration: a, content: content)
        let surface = try XCTUnwrap(backdrop.subviews.first as? ShelfColorSurface)
        let layer = try XCTUnwrap(surface.layer as? CAGradientLayer)
        XCTAssertEqual(layer.colors?.count, 2)
        XCTAssertEqual(layer.startPoint, CGPoint(x: 0, y: 1))
        XCTAssertEqual(layer.endPoint, CGPoint(x: 1, y: 0))
        XCTAssertEqual(surface.alphaValue, 0.6, accuracy: 0.01)
        XCTAssertEqual(backdrop.layer?.borderColor?.alpha ?? -1, 0.35, accuracy: 0.01)
        XCTAssertEqual(backdrop.layer?.cornerRadius, 8)
        XCTAssertEqual(content.alphaValue, 1)
        a.gradient = .none
        a.border = .none
        a.cornerRadius = 24
        a.backgroundOpacity = 0
        backdrop.apply(a)
        XCTAssertTrue(surface === backdrop.subviews.first)
        XCTAssertEqual(backdrop.layer?.borderWidth, 0)
        XCTAssertEqual(backdrop.layer?.cornerRadius, 18)
        XCTAssertEqual(surface.alphaValue, 0)
        XCTAssertEqual(content.alphaValue, 1)
        for material in ShelfMaterial.allCases {
            a.material = material
            a.backgroundOpacity = 0
            backdrop.apply(a)
            XCTAssertEqual(content.alphaValue, 1)
            XCTAssertTrue(content.isDescendant(of: backdrop))
            if #available(macOS 26, *), let optics = backdrop.subviews.first as? ClearShelfGlass {
                XCTAssertTrue(optics.glass.isHidden)
                XCTAssertEqual(optics.glass.alphaValue, 0)
            }
        }
    }

    @MainActor func testMonochromePreservesOpeningsAndConvertsOpaquePaperInsteadOfPaintingASquare() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8,
                                              bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for transparent in [false, true] {
            context.clear(CGRect(x: 0, y: 0, width: 20, height: 20))
            if !transparent {
                context.setFillColor(gray: 1, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            }
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 4, y: 4, width: 6, height: 12))
            context.setFillColor(gray: 0, alpha: 0.55)
            context.fill(CGRect(x: 12, y: 4, width: 3, height: 12))
            let image = try XCTUnwrap(context.makeImage())
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ShelfMonochrome.mask(for: image)))
            XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 2, y: 10)).alphaComponent, 0, accuracy: 0.02)
            XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 5, y: 10)).alphaComponent, 1, accuracy: 0.02)
            XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 11, y: 10)).alphaComponent, 0, accuracy: 0.02)
            XCTAssertEqual(try XCTUnwrap(bitmap.colorAt(x: 13, y: 10)).alphaComponent, 0.55, accuracy: 0.03)
        }
    }
}
