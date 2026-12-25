import AppKit
import MBARCore
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MBAR

final class ShelfForegroundTests: XCTestCase {
    /// Exercise the actual window compositor. The filter includes only the three
    /// synthetic test windows and the two samples are never written to disk.
    @MainActor func testAdaptiveInkTracksTheBackgroundWithoutPaintingIconTiles() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_TEST_GLASS_INK"] == "1" else {
            throw XCTSkip("Opt-in WindowServer foreground test.")
        }
        guard #available(macOS 26, *),
              !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            throw XCTSkip("Requires native glass and transparency.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let frame = CGRect(x: floor(screen.visibleFrame.midX) - 150, y: floor(screen.visibleFrame.midY), width: 300, height: 86)
        let board = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let backdrop = Background(frame: CGRect(origin: .zero, size: frame.size))
        board.hasShadow = false
        board.animationBehavior = .none
        board.contentView = backdrop
        board.level = .floating
        board.orderFrontRegardless()
        let icon = NSImage(size: CGSize(width: 20, height: 20), flipped: false) { _ in
            NSColor.black.setFill()
            CGRect(x: 3, y: 4, width: 14, height: 12).fill()
            NSGraphicsContext.current?.cgContext.clear(CGRect(x: 8, y: 4, width: 2, height: 12))
            return true
        }
        icon.isTemplate = true
        func row(reference: Bool, swapped: Bool) -> some View {
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { index in
                    HStack(spacing: 6) {
                        if reference {
                            Image(nsImage: icon).renderingMode(.template).resizable()
                                .interpolation(.high).scaledToFit().frame(width: 20, height: 20)
                                .foregroundStyle(((index == 0) != swapped || index == 2) ? Color.black : Color.white)
                        } else {
                            ShelfGlyph(image: icon, onClearGlass: true).frame(width: 20, height: 20)
                        }
                        if reference {
                            Text("状态").font(.system(size: 14, weight: .medium))
                                .foregroundStyle(swapped && index == 0 ? Color.white : Color.black)
                        } else {
                            Text("状态").font(.system(size: 14, weight: .medium))
                                .shelfInk(clearGlass: true, treatment: .automatic)
                        }
                    }.padding(.leading, 12).frame(width: 100, height: 38, alignment: .leading)
                }
            }.shelfInkSurface(clearGlass: !reference, treatment: .automatic)
        }
        let host = NSHostingView(rootView: row(reference: false, swapped: false))
        let upper = CGRect(x: frame.minX, y: frame.maxY - 38, width: 300, height: 38)
        let shelf = ShelfPanel(contentRect: upper, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        shelf.animationBehavior = .none
        shelf.isOpaque = false
        shelf.backgroundColor = .clear
        shelf.level = .popUpMenu
        var appearance = try XCTUnwrap(ShelfAppearancePreset.builtIns.first { $0.id == "apple-glass" }).appearance
        appearance.frostAmount = 0
        shelf.contentView = ShelfBackdrop(frame: CGRect(origin: .zero, size: upper.size), configuration: appearance, content: host)
        shelf.orderFrontRegardless()
        let referenceHost = NSHostingView(rootView: row(reference: true, swapped: false))
        let reference = NSPanel(contentRect: upper.offsetBy(dx: 0, dy: -48), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        reference.contentView = referenceHost
        reference.level = .popUpMenu
        reference.backgroundColor = .clear
        reference.isOpaque = false
        reference.hasShadow = false
        reference.orderFrontRegardless()
        defer { reference.orderOut(nil); shelf.orderOut(nil); board.orderOut(nil) }

        // In the last two cases a sharp boundary runs through both solid
        // strokes of one icon and through the middle of one app label.
        for (swapped, split) in [(false, false), (true, false), (false, true), (true, true)] {
            backdrop.split = split
            referenceHost.rootView = row(reference: true, swapped: swapped)
            backdrop.swapped = swapped
            backdrop.needsDisplay = true
            try await Task.sleep(for: .milliseconds(500))
            let windows = try await SCShareableContent.currentProcess
            let number = try XCTUnwrap(screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)
            let display = try XCTUnwrap(windows.displays.first { $0.displayID == number.uint32Value })
            let own = windows.windows.filter { [board.windowNumber, shelf.windowNumber, reference.windowNumber].contains(Int($0.windowID)) }
            guard own.count == 3 else { return XCTFail("All test windows must be visible.") }
            let filter = SCContentFilter(display: display, including: own)
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY,
                                       width: frame.width, height: frame.height)
            // Downsampling the reference row to 1x averaged solid text stems
            // with their antialiased edges. Compare at the display's pixel grid.
            let scale = Int(screen.backingScaleFactor)
            config.width = 300 * scale
            config.height = Int(frame.height) * scale
            config.showsCursor = false
            config.ignoreShadowsDisplay = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            let bitmap = NSBitmapImageRep(cgImage: image)
            func pixel(_ x: Int, _ y: Int = 19) -> NSColor {
                bitmap.colorAt(x: x * scale, y: y * scale)!.usingColorSpace(.sRGB)!
            }
            for index in 0..<3 {
                let start = index * 100
                let bright = (index == 0) != swapped || index == 2
                let solid = pixel(start + 17)
                let gap = pixel(start + 20)
                let exterior = pixel(start + 34)
                let corner = pixel(start + 13)
                if split && index == 0 {
                    let firstStroke = solid.redComponent
                    let secondStroke = pixel(start + 26).redComponent
                    XCTAssertLessThan(abs(firstStroke - secondStroke), 0.08,
                                      "One icon must keep one ink across the light/dark boundary.")
                    XCTAssertTrue(firstStroke < 0.2 || firstStroke > 0.8)
                    // Use the reference drawing to locate actual solid text strokes:
                    // this is independent of font rasterization on the current Mac.
                    var tones = [CGFloat]()
                    for y in 11 * scale..<27 * scale {
                        for x in 38 * scale..<68 * scale {
                            let ref = bitmap.colorAt(x: x, y: y + 48 * scale)!.usingColorSpace(.sRGB)!
                            if swapped ? ref.redComponent > 0.98 : ref.redComponent < 0.02 {
                                tones.append(bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!.redComponent)
                            }
                        }
                    }
                    XCTAssertGreaterThan(tones.count, 10)
                    if let high = tones.max(), let low = tones.min() {
                        XCTAssertLessThan(high - low, 0.12, "One label must keep one ink.")
                    }
                    continue
                }
                if bright { XCTAssertLessThan(solid.redComponent, 0.2) }
                else { XCTAssertGreaterThan(solid.redComponent, 0.8) }
                XCTAssertEqual(solid.redComponent, solid.greenComponent, accuracy: 0.04)
                XCTAssertEqual(solid.greenComponent, solid.blueComponent, accuracy: 0.04)
                // Compare the small cutout to the same template drawn directly in
                // the reference row at the same scale and pixel phase.
                let referenceGap = pixel(start + 20, 67)
                XCTAssertEqual(gap.redComponent, referenceGap.redComponent, accuracy: 0.04)
                XCTAssertEqual(gap.greenComponent, referenceGap.greenComponent, accuracy: 0.04)
                XCTAssertEqual(gap.blueComponent, referenceGap.blueComponent, accuracy: 0.04)
                XCTAssertEqual(corner.redComponent, exterior.redComponent, accuracy: 0.04)
                XCTAssertEqual(corner.greenComponent, exterior.greenComponent, accuracy: 0.04)
                XCTAssertEqual(corner.blueComponent, exterior.blueComponent, accuracy: 0.04)
                var readableStrokes = 0
                for y in 11..<27 {
                    for x in 38..<68 {
                        let p = pixel(start + x, y)
                        if bright ? max(p.redComponent, p.greenComponent, p.blueComponent) < 0.2
                                  : min(p.redComponent, p.greenComponent, p.blueComponent) > 0.8 {
                            readableStrokes += 1
                        }
                    }
                }
                XCTAssertGreaterThan(readableStrokes, 12, "The app label should have readable strokes on every field.")
            }
        }
    }

    @MainActor func testQuietPresetRejectsWebTextAndAdaptsToAChangingPage() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_TEST_GLASS_INK"] == "1",
              #available(macOS 26, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            throw XCTSkip("Opt-in native glass contrast probe.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let rect = CGRect(x: floor(screen.visibleFrame.midX) - 120, y: floor(screen.visibleFrame.midY), width: 240, height: 40)
        let local = CGRect(origin: .zero, size: rect.size)
        let page = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let paper = NSView(frame: local)
        paper.wantsLayer = true
        page.contentView = paper
        page.hasShadow = false
        page.level = .floating
        page.orderFrontRegardless()
        let stripe = CALayer()
        stripe.frame = CGRect(x: 116, y: 10, width: 3, height: 20)
        paper.layer?.addSublayer(stripe)
        let shelf = ShelfPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        shelf.isOpaque = false
        shelf.backgroundColor = .clear
        shelf.level = .popUpMenu
        shelf.hidesOnDeactivate = false
        let preset = try XCTUnwrap(ShelfAppearancePreset.builtIns.first { $0.id == "quiet-glass" }).appearance
        func sampleRow(_ treatment: ShelfIconTreatment) -> some View {
            HStack(spacing: 8) {
                Rectangle().frame(width: 14, height: 14).shelfInk(clearGlass: true, treatment: treatment)
                Text("状态").font(.system(size: 14, weight: .medium)).shelfInk(clearGlass: true, treatment: treatment)
                Spacer()
            }.padding(.horizontal, 18)
                .frame(width: rect.width, height: rect.height)
                .shelfInkSurface(clearGlass: true, treatment: treatment)
        }
        let host = NSHostingView(rootView: sampleRow(preset.iconTreatment))
        let surface = ShelfBackdrop(frame: local, configuration: preset, content: host)
        shelf.contentView = surface
        shelf.orderFrontRegardless()
        defer { shelf.orderOut(nil); page.orderOut(nil) }
        let id = try XCTUnwrap(screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)
        let cases: [(Bool, ShelfIconTreatment, NSAppearance.Name)] = [
            (true, preset.iconTreatment, .aqua), (false, preset.iconTreatment, .aqua),
            (true, .lightInk, .aqua), (false, .darkInk, .darkAqua),
            (true, .system, .darkAqua), (false, .system, .aqua)
        ]
        for (whitePage, treatment, scheme) in cases {
            shelf.appearance = NSAppearance(named: scheme)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            paper.layer?.backgroundColor = (whitePage ? NSColor.white : .black).cgColor
            stripe.backgroundColor = (whitePage ? NSColor.black : .white).cgColor
            CATransaction.commit()
            var appearance = preset
            appearance.iconTreatment = treatment
            surface.apply(appearance)
            host.rootView = sampleRow(treatment)
            try await Task.sleep(for: .milliseconds(400))
            let available = try await SCShareableContent.currentProcess
            let display = try XCTUnwrap(available.displays.first { $0.displayID == id.uint32Value })
            let ids = ([page, shelf] + (shelf.childWindows ?? [])).map(\.windowNumber)
            let windows = available.windows.filter { ids.contains(Int($0.windowID)) }
            XCTAssertEqual(windows.count, 3)
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: rect.minX - screen.frame.minX, y: screen.frame.maxY - rect.maxY,
                                       width: rect.width, height: rect.height)
            config.width = Int(rect.width)
            config.height = Int(rect.height)
            config.showsCursor = false
            config.includeChildWindows = false
            config.ignoreShadowsDisplay = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, including: windows),
                                                                   configuration: config)
            let bitmap = NSBitmapImageRep(cgImage: image)
            func luminance(_ x: Int, _ y: Int = 20) -> CGFloat {
                let rgb = bitmap.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
                func linear(_ v: CGFloat) -> CGFloat {
                    v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
                }
                return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
            }
            let ink = luminance(25)
            let background = luminance(86)
            let darkInk = treatment == .darkInk || (treatment == .automatic && whitePage)
                || (treatment == .system && scheme == .aqua)
            let ratio = (max(ink, background) + 0.05) / (min(ink, background) + 0.05)
            XCTAssertEqual(ink < background, darkInk)
            XCTAssertGreaterThan(ratio, 4.5, "Insufficient contrast for \(treatment) on white page = \(whitePage)")
            let strokes = (40..<70).flatMap { x in (12..<28).map { y in luminance(x, y) } }
            let legible = strokes.filter { tone in
                darkInk ? (background + 0.05) / (tone + 0.05) > 3 : (tone + 0.05) / (background + 0.05) > 3
            }
            XCTAssertGreaterThan(legible.count, 12)
            // A thin contrasting stroke on the web page should recede through the material.
            let interference = abs(background - luminance(117))
            XCTAssertLessThan(interference, 0.3)
            print("GLASS_TEST whitePage=\(whitePage) treatment=\(treatment) ratio=\(ratio) interference=\(interference)")
        }
    }

    private final class Background: NSView {
        var swapped = false
        var split = false
        override func draw(_ dirtyRect: NSRect) {
            let fields: [NSColor] = [swapped ? .black : .white, swapped ? .white : .black,
                                      NSColor(srgbRed: 0.18, green: 0.83, blue: 0.42, alpha: 1)]
            for (i, color) in fields.enumerated() {
                color.setFill()
                CGRect(x: CGFloat(i) * 100, y: 0, width: 100, height: bounds.height).fill()
            }
            if split {
                (swapped ? NSColor.white : NSColor.black).setFill()
                CGRect(x: 23, y: 48, width: 30, height: 38).fill()
            }
        }
    }
}
