import AppKit
import MBARCore
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MBAR

/// A non-key window has noticeably different optics on macOS 27. Exercise the
/// same *key*, nonactivating panel the app opens, using only our own windows.
final class ShelfFocusedInkTests: XCTestCase {
    @MainActor func testFocusedQuietGlassHasSolidInkAcrossSizesAndKeepsStatusAlpha() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_TEST_GLASS_INK"] == "1",
              #available(macOS 26, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            throw XCTSkip("Opt-in native glass contrast test.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let displayID = try XCTUnwrap((screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.uint32Value)
        let sizes: [CGFloat] = [12, 14, 17.1, 19.5, 21, 24, 28]
        let slot = 36
        let size = CGSize(width: (sizes.count + 4) * slot, height: 36)
        let frame = CGRect(x: floor(screen.visibleFrame.midX - size.width / 2), y: floor(screen.visibleFrame.midY), width: size.width, height: size.height)
        let local = CGRect(origin: .zero, size: size)
        let page = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        page.hidesOnDeactivate = false
        page.level = .floating
        page.hasShadow = false
        let surface = NSView(frame: local)
        surface.wantsLayer = true
        page.contentView = surface

        let shelf = ShelfPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        shelf.level = .popUpMenu
        shelf.isOpaque = false
        shelf.hidesOnDeactivate = false
        shelf.isFloatingPanel = true
        shelf.backgroundColor = .clear
        let previous = NSWorkspace.shared.frontmostApplication
        defer {
            shelf.orderOut(nil)
            page.orderOut(nil)
            if NSApp.isActive, let previous, previous.processIdentifier != getpid() { previous.activate() }
        }
        let source = NSImage(size: .init(width: 24, height: 24), flipped: false) { rect in
            NSColor.black.setFill()
            rect.insetBy(dx: 1, dy: 1).fill()
            return true
        }
        source.isTemplate = true
        let status = HStack(spacing: 2) {
            ForEach([0.25, 0.55, 1.0], id: \.self) { opacity in
                Rectangle().opacity(opacity).frame(width: 6, height: 12)
            }
        }
        let preset = try XCTUnwrap(ShelfAppearancePreset.builtIns.first { $0.id == "quiet-glass" })
        @MainActor func row(_ light: Bool, appearance: ShelfAppearance) -> some View {
            HStack(spacing: 0) {
                ForEach(sizes.indices, id: \.self) { index in
                    ShelfGlyph(image: source, onClearGlass: true)
                        .frame(width: sizes[index], height: sizes[index])
                        .frame(width: CGFloat(slot))
                }
                ForEach(["gearshape", "lock.fill"], id: \.self) { name in
                    ShelfGlyph(systemName: name, onClearGlass: true)
                        .frame(width: 14, height: 14)
                        .frame(width: CGFloat(slot))
                }
                status.shelfInk(clearGlass: true, treatment: .automatic).frame(width: CGFloat(slot))
                status.foregroundStyle(light ? Color.black : Color.white).frame(width: CGFloat(slot))
            }
            .frame(width: size.width, height: size.height)
            .shelfInkSurface(appearance)
        }
        let host = NSHostingView(rootView: row(false, appearance: preset.appearance))
        shelf.contentView = ShelfBackdrop(frame: local, configuration: preset.appearance, content: host)
        page.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        shelf.makeKeyAndOrderFront(nil)
        shelf.makeFirstResponder(host)
        @MainActor func sampleFields(in view: NSView) -> Int {
            if view is NSGlassEffectView { return 1 }
            return view.subviews.reduce(0) { $0 + sampleFields(in: $1) }
        }
        let opposite = CALayer()
        opposite.frame = CGRect(x: 0, y: 0, width: size.width / 5, height: size.height)
        surface.layer?.addSublayer(opposite)
        let cases = [(24, false, false), (232, false, false), (24, true, false), (232, true, false),
                     (24, true, true), (232, true, true)]
        for (level, whole, mixed) in cases {
            var appearance = preset.appearance
            appearance.wholeShelfInk = whole
            host.rootView = row(level > 128, appearance: appearance)
            let gray = CGFloat(level) / 255
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            surface.layer?.backgroundColor = NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1).cgColor
            opposite.backgroundColor = (level < 128 ? NSColor.white : NSColor.black).cgColor
            opposite.isHidden = !mixed
            CATransaction.commit()
            try await Task.sleep(for: .milliseconds(450))
            XCTAssertTrue(shelf.isKeyWindow)
            let fields = sampleFields(in: host)
            XCTAssertEqual(fields, whole ? 2 : 2 * (sizes.count + 3))
            let content = try await SCShareableContent.currentProcess
            let display = try XCTUnwrap(content.displays.first { $0.displayID == displayID })
            let ids = ([page, shelf] + (shelf.childWindows ?? [])).map(\.windowNumber)
            let windows = content.windows.filter { ids.contains(Int($0.windowID)) }
            XCTAssertEqual(windows.count, 3)
            let config = SCStreamConfiguration()
            config.sourceRect = CGRect(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY, width: size.width, height: size.height)
            let scale = Int(screen.backingScaleFactor)
            config.width = Int(size.width) * scale
            config.height = Int(size.height) * scale
            config.showsCursor = false
            config.ignoreShadowsDisplay = true
            config.includeChildWindows = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, including: windows), configuration: config)
            let pixels = NSBitmapImageRep(cgImage: image)
            func red(_ x: Int, _ y: Int = 18) -> CGFloat {
                pixels.colorAt(x: x * scale, y: y * scale)!.usingColorSpace(.sRGB)!.redComponent
            }
            let light = level > 128
            let paper = red(slot * 5)
            var tones = sizes.indices.map { red(slot * $0 + slot / 2) }
            for i in sizes.count...sizes.count + 1 {
                let center = i * slot + slot / 2
                var peak: CGFloat = light ? 1 : 0
                for x in (center - 8) * scale..<(center + 8) * scale {
                    for y in 10 * scale..<26 * scale {
                        let c = pixels.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!.redComponent
                        peak = light ? min(peak, c) : max(peak, c)
                    }
                }
                tones.append(peak)
            }
            print("FOCUSED_INK fields=\(fields) mixed=\(mixed) paper=\(Int((paper * 255).rounded())) solids=\(tones.map { Int(($0 * 255).rounded()) })")
            for (i, tone) in tones.enumerated() {
                XCTAssertEqual(tone, light ? 0 : 1, accuracy: 0.055, "Slot \(i), backdrop \(level)")
            }
            if mixed { continue }
            // Compare the same 25%, 55%, 100% drawing directly, so the display
            // profile and compositor's blending space are common to both.
            let center = Int(size.width) - slot - slot / 2
            for x in [center - 8, center, center + 8] {
                XCTAssertEqual(red(x), red(x + slot), accuracy: 0.04, "Status indicator at \(x), backdrop \(level)")
            }
        }
    }
}
