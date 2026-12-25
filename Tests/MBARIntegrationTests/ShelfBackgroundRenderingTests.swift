import AppKit
import MBARCore
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MBAR

final class ShelfBackgroundRenderingTests: XCTestCase {
    @MainActor func testNarrowDisplayCaptureAndFullWidthHaveIdenticalSyntheticCrops() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_TEST_GLASS_OPTICS"] == "1", #available(macOS 14.4, *) else {
            throw XCTSkip("Opt-in test of a display-local source rectangle.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let id = try XCTUnwrap(screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)
        let row = CGRect(x: floor(screen.visibleFrame.midX) - 120, y: floor(screen.visibleFrame.midY), width: 240, height: 34)
        let panel = NSPanel(contentRect: row, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        let board = NSView(frame: CGRect(origin: .zero, size: row.size))
        board.wantsLayer = true
        panel.contentView = board
        let origins: [CGFloat] = [21.5, 106]
        for (index, x) in origins.enumerated() {
            let mark = CALayer()
            mark.frame = CGRect(x: x + 5, y: 7, width: 10 + CGFloat(index * 5), height: 16)
            mark.backgroundColor = (index == 0 ? NSColor.red : .blue).cgColor
            board.layer?.addSublayer(mark)
        }
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(280))
        let available = try await SCShareableContent.currentProcess
        let display = try XCTUnwrap(available.displays.first { $0.displayID == id.uint32Value })
        let target = try XCTUnwrap(available.windows.first { Int($0.windowID) == panel.windowNumber })
        let filter = SCContentFilter(display: display, including: [target])
        filter.includeMenuBar = false
        let scale = CGFloat(filter.pointPixelScale)
        // Treat the fixture's top as the logical menu band, away from the real one.
        let area = CGRect(x: 0, y: 0, width: display.frame.width, height: row.height)
        let items = origins.map { CGRect(x: row.minX - screen.frame.minX + $0, y: 0, width: 26, height: row.height) }
        @MainActor func capture(_ fullWidth: Bool) async throws -> [Data] {
            let strip = try XCTUnwrap(SnapshotStrip(items: items, display: area, scale: scale, fullWidth: fullWidth))
            let config = SCStreamConfiguration()
            config.sourceRect = strip.sourceRect.offsetBy(dx: 0, dy: screen.frame.maxY - row.maxY)
            config.width = Int(strip.pixels.width)
            config.height = Int(strip.pixels.height)
            config.ignoreShadowsDisplay = true
            config.shouldBeOpaque = false
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return try items.map { frame in
                let crop = try XCTUnwrap(strip.crop(for: frame))
                let part = try XCTUnwrap(image.cropping(to: crop))
                let validated = try XCTUnwrap(NativeIconQuality.prepare(part, sourcePointSize: frame.size))
                return validated.image.png
            }
        }
        let baseline = try await capture(true)
        let narrow = try await capture(false)
        XCTAssertNotEqual(baseline[0], baseline[1])
        XCTAssertEqual(narrow, baseline)
    }

    /// Inspect the compositor, rather than assuming NSView.alphaValue is
    /// honored equally by visual-effect, glass and ordinary color surfaces.
    @MainActor func testMaterialOpacityChangesTheBackgroundOnlyAndKeepsPaddingHittable() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_TEST_GLASS_OPTICS"] == "1",
              #available(macOS 26, *),
              !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency,
              !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else {
            throw XCTSkip("Opt-in comparison of test windows with transparency.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let number = try XCTUnwrap(screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)
        let frame = NSRect(x: floor(screen.visibleFrame.midX) - 110, y: floor(screen.visibleFrame.midY),
                           width: 220, height: 40)
        let board = NSPanel(contentRect: frame.insetBy(dx: -20, dy: -10), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        board.backgroundColor = NSColor(srgbRed: 0.88, green: 0.04, blue: 0.45, alpha: 1)
        board.hasShadow = false
        board.level = .floating
        board.hidesOnDeactivate = false
        let shelf = ShelfPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        shelf.backgroundColor = .clear
        shelf.hasShadow = false
        shelf.isOpaque = false
        shelf.appearance = NSAppearance(named: .aqua)
        shelf.hidesOnDeactivate = false
        shelf.level = .popUpMenu
        let previous = NSWorkspace.shared.frontmostApplication
        defer {
            shelf.orderOut(nil)
            board.orderOut(nil)
            if NSApp.isActive, let previous, previous.processIdentifier != getpid() { previous.activate() }
        }
        var appearance = ShelfAppearance(material: .color, tint: ShelfTint(red: 0.12, green: 0.78, blue: 0.95),
                                         intensity: 0.96, opacity: 1, frostAmount: 0.9, iconTreatment: .custom,
                                         iconTint: ShelfTint(red: 0.12, green: 0.82, blue: 0.28))
        let icon = NSImage(size: CGSize(width: 16, height: 16), flipped: false) { bounds in
            NSColor.black.setFill()
            bounds.insetBy(dx: 1, dy: 1).fill()
            return true
        }
        icon.isTemplate = true
        @MainActor func row(_ style: ShelfAppearance) -> some View {
            HStack(spacing: 4) {
                ShelfItemGlyph(image: icon, appearance: style, style: .init(), preserveOriginal: false)
                    .frame(width: 16, height: 16)
                ShelfItemGlyph(image: icon, appearance: style, style: .init(mode: .custom, tint: .white), preserveOriginal: false)
                    .frame(width: 16, height: 16)
                Spacer(minLength: 1)
            }.padding(.leading, 20)
            .frame(width: 220, height: 40).shelfInkSurface(style)
        }
        let host = NSHostingView(rootView: row(appearance))
        let backdrop = ShelfBackdrop(frame: .init(origin: .zero, size: frame.size), configuration: appearance, content: host)
        shelf.contentView = backdrop
        board.orderFrontRegardless()
        shelf.makeKeyAndOrderFront(nil)

        typealias RGB = SIMD3<Double>
        func distance(_ a: RGB, _ b: RGB) -> Double {
            let d = a - b
            return max(abs(d.x), abs(d.y), abs(d.z))
        }
        for material in ShelfMaterial.allCases {
            appearance.material = material
            var colors = [RGB]()
            for opacity in [0.0, 0.5, 1.0] {
                appearance.backgroundOpacity = opacity
                backdrop.apply(appearance)
                host.rootView = row(appearance)
                backdrop.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(330))
                let available = try await SCShareableContent.currentProcess
                let display = try XCTUnwrap(available.displays.first { $0.displayID == number.uint32Value })
                let ids = ([board, shelf] + (shelf.childWindows ?? [])).map(\.windowNumber)
                let windows = available.windows.filter { ids.contains(Int($0.windowID)) }
                XCTAssertEqual(windows.count, ids.count)
                let config = SCStreamConfiguration()
                config.sourceRect = NSRect(x: board.frame.minX - screen.frame.minX, y: screen.frame.maxY - board.frame.maxY,
                                           width: board.frame.width, height: board.frame.height)
                config.width = Int(board.frame.width)
                config.height = Int(board.frame.height)
                config.showsCursor = false
                config.colorSpaceName = CGColorSpace.sRGB
                config.ignoreShadowsDisplay = true
                config.includeChildWindows = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, including: windows),
                                                                       configuration: config)
                let raster = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
                raster.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let bytes = try XCTUnwrap(raster.data).assumingMemoryBound(to: UInt8.self)
                func rgb(_ x: Int) -> RGB {
                    let start = (image.width * 30 + x) * 4
                    return RGB(Double(bytes[start]), Double(bytes[start + 1]), Double(bytes[start + 2])) / 255
                }
                let base = rgb(130)
                let tint = rgb(48)
                colors.append(base)
                XCTAssertLessThan(distance(tint, RGB(0.12, 0.82, 0.28)), 0.04, "\(material), \(opacity), \(tint)")
                XCTAssertLessThan(distance(rgb(68), RGB(repeating: 1)), 0.035, "Per-app tint on \(material)")
                if opacity == 0 {
                    XCTAssertLessThan(distance(base, rgb(8)), 0.025, "\(material) should be transparent")
                    let hit = NSWindow.windowNumber(at: NSPoint(x: frame.midX, y: frame.midY), belowWindowWithWindowNumber: 0)
                    XCTAssertEqual(hit, shelf.windowNumber, "Transparent padding should be hittable on \(material)")
                }
            }
            print("MATERIAL_ALPHA \(material) RGB=\(colors)")
            XCTAssertGreaterThan(distance(colors[0], colors[2]), 0.12, material.rawValue)
            XCTAssertGreaterThan(distance(colors[1], colors[0]), 0.03, material.rawValue)
            XCTAssertGreaterThan(distance(colors[1], colors[2]), 0.03, material.rawValue)
        }
    }
}
