import MBARCore
import XCTest

final class ShelfStyleTests: XCTestCase {
    func testHexUsesSRGBAndRejectsPartialAndAlphaInputs() {
        XCTAssertEqual(ShelfTint(hex: " #aBc123\n")?.hex, "#ABC123")
        XCTAssertEqual(ShelfTint(hex: "aaa")?.hex, "#AAAAAA")
        XCTAssertEqual(ShelfTint(red: 0.5, green: 0, blue: 1).hex, "#8000FF")
        for invalid in ["#1234", "#AB12FF80", "++2222", "ff000g", "a b", "0x1234", "", "12"] {
            XCTAssertNil(ShelfTint(hex: invalid))
        }
    }

    func testLegacyGlassRetainsItsOpticsAndNewFieldsAreBounded() throws {
        let legacy = Data(#"{"material":"quietGlass","opacity":0.74,"tint":{"red":0.2,"green":0.3,"blue":0.4},"intensity":0.45}"#.utf8)
        var appearance = try JSONDecoder().decode(ShelfAppearance.self, from: legacy)
        XCTAssertEqual(appearance.backgroundOpacity, 1)
        XCTAssertEqual(appearance.iconOpacity, 1)
        XCTAssertFalse(appearance.monochrome)
        XCTAssertEqual(appearance.cornerRadius, 16)
        XCTAssertEqual(appearance.border, .automatic)
        appearance.backgroundOpacity = 0.42
        appearance.material = .translucent
        XCTAssertEqual(appearance.backgroundOpacity, 0.74)
        appearance.backgroundOpacity = 0
        appearance.material = .quietGlass
        XCTAssertEqual(appearance.backgroundOpacity, 0.42)
        appearance.iconOpacity = .nan
        appearance.cornerRadius = 1000
        appearance.borderOpacity = -1
        var settings = ShelfAppearancePreferences()
        settings.customize(appearance)
        XCTAssertEqual(settings.appearance.iconOpacity, 1)
        XCTAssertEqual(settings.appearance.opacity, 0)
        XCTAssertEqual(settings.appearance.cornerRadius, 24)
        XCTAssertEqual(settings.appearance.borderOpacity, 0)
    }

    func testDecorationsAndIndependentOpacityRoundTripWithCustomPreset() throws {
        var prefs = ShelfAppearancePreferences()
        var a = prefs.appearance
        a.material = .color
        a.tint = try XCTUnwrap(ShelfTint(hex: "051720"))
        a.gradient = .diagonal
        a.endTint = try XCTUnwrap(ShelfTint(hex: "8552A0"))
        a.backgroundOpacity = 0.67
        a.iconTreatment = .custom
        a.iconTint = try XCTUnwrap(ShelfTint(hex: "66FFCA"))
        a.monochrome = true
        a.iconOpacity = 0.89
        a.cornerRadius = 7
        a.border = .custom
        a.borderTint = try XCTUnwrap(ShelfTint(hex: "334455"))
        a.borderOpacity = 0.24
        prefs.customize(a)
        XCTAssertTrue(prefs.save(named: "山海"))
        let newID = prefs.selectedID
        prefs.select("frost")
        var saved = try JSONDecoder().decode(ShelfAppearancePreferences.self, from: JSONEncoder().encode(prefs))
        saved.select(newID)
        XCTAssertEqual(saved.appearance, a)
        XCTAssertEqual(saved.appearance.iconTint.hex, "#66FFCA")
        XCTAssertEqual(saved.appearance.backgroundOpacity, 0.67)
        XCTAssertEqual(Set(saved.presets.map(\.id)).count, saved.presets.count)
    }

    func testAutomaticFlatInkUsesColorAndTransparencyIndependentlyOfSystemTheme() throws {
        var a = ShelfAppearancePreset.builtIns[0].appearance
        a.material = .color
        a.backgroundOpacity = 1
        a.tint = try XCTUnwrap(ShelfTint(hex: "181818"))
        XCTAssertEqual(a.automaticInk(darkSystem: false, opaque: false), .lightInk)
        a.tint = try XCTUnwrap(ShelfTint(hex: "E8E8E8"))
        XCTAssertEqual(a.automaticInk(darkSystem: true, opaque: false), .darkInk)
        a.backgroundOpacity = 0.05
        XCTAssertEqual(a.automaticInk(darkSystem: true, opaque: false), .lightInk)
        XCTAssertEqual(a.automaticInk(darkSystem: true, opaque: true), .darkInk)
        XCTAssertGreaterThan(a.tint.luminance, 0.8)
    }

    func testSpacingMatchesStripAndGridGeometryWithoutShrinkingTargets() {
        let items = Array(repeating: CGFloat(24), count: 5)
        func size(_ style: ShelfStyle, _ spacing: ShelfSpacing) -> CGSize {
            ShelfMetrics.size(style: style, itemWidths: items, available: CGSize(width: 800, height: 600),
                              showsLock: true, spacing: spacing)
        }
        let delta = ShelfSpacing.roomy.points - ShelfSpacing.compact.points
        XCTAssertEqual(size(.strip, .roomy).width - size(.strip, .compact).width, delta * 4)
        XCTAssertEqual(size(.grid, .roomy).height - size(.grid, .compact).height, delta)
        XCTAssertEqual(size(.list, .roomy).height - size(.list, .compact).height, delta * 4)
        for spacing in ShelfSpacing.allCases {
            let grid = size(.grid, spacing)
            XCTAssertEqual(ShelfMetrics.gridColumns(for: grid.width, itemCount: 5, spacing: spacing), 4)
        }
    }
}
