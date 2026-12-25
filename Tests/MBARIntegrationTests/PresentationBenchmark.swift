import AppKit
import Darwin
import MBARCore
import SwiftUI
import XCTest
@testable import MBAR

/// Same synthetic scene can be run on build 28 and on the candidate. Timings
/// cover the test process through the first CA commit, not display latency or
/// WindowServer/GPU power. No AX calls, real icon reads or input monitoring.
final class PresentationBenchmark: XCTestCase {
    @MainActor func testQuietShelfPresentationAndStationaryCPU() async throws {
        guard ProcessInfo.processInfo.environment["MBAR_BENCH_PRESENT"] == "1" else { return }
        guard #available(macOS 26, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            throw XCTSkip("Requires transparent glass.")
        }
        _ = NSApplication.shared
        let screen = try XCTUnwrap(NSScreen.main)
        let id = "MBAR.PresentationTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let previous = NSWorkspace.shared.frontmostApplication
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
            if NSApp.isActive, let previous, previous.processIdentifier != getpid() { previous.activate() }
        }
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults,
                             isAccessibilityTrusted: { true }, scanMenuItems: { _ in XCTFail("Unexpected scan") })
        let names = ["moon.stars.fill", "waveform", "headphones", "cup.and.saucer", "sun.max",
                     "circle.grid.3x3.fill", "display", "bell.fill", "wifi", "calendar"]
        model.items = names.enumerated().map { n, name in
            MenuItem(id: name, bundle: "local.fixture.\(n)", name: name, title: name, pid: getpid(),
                     element: AXUIElementCreateApplication(getpid()), frame: nil)
        }
        model.policy = ShelfPolicy(assignments: Dictionary(uniqueKeysWithValues: model.items.map { ($0.bundle, .automatic) }))
        for name in names {
            let icon = try XCTUnwrap(NSImage(systemSymbolName: name, accessibilityDescription: nil)?.copy() as? NSImage)
            icon.size = .init(width: 18, height: 18)
            icon.isTemplate = true
            model.previews[name] = icon
        }
        model.shelfIconScale = 0.95
        model.shelfToolsSide = .left
        model.selectShelfPreset("quiet-glass")
        let size = ShelfMetrics.size(style: .strip, itemWidths: model.collected.map(model.previewWidth),
                                     available: screen.visibleFrame.size, showsLock: true, scale: model.shelfIconScale,
                                     tallestGlyphHeight: model.shelfMaxGlyphHeight)
        let frame = CGRect(x: floor(screen.visibleFrame.midX - size.width / 2),
                           y: floor(screen.visibleFrame.minY + 98), width: size.width, height: size.height)
        let background = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        background.backgroundColor = NSColor(white: 0.1, alpha: 1)
        background.level = .floating
        background.hidesOnDeactivate = false
        background.hasShadow = false
        background.orderFrontRegardless()
        defer { background.orderOut(nil) }
        @MainActor func fields(_ view: NSView) -> Int {
            if view is NSGlassEffectView { return 1 }
            return view.subviews.reduce(0) { $0 + fields($1) }
        }
        func usage() -> rusage_info_v4 {
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &info) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
                }
            }
            XCTAssertEqual(result, 0)
            return info
        }
        @MainActor func stationary(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(450))
            let before = usage()
            let cpu = clock()
            try await Task.sleep(for: .seconds(4))
            let elapsed = Double(clock() - cpu) / Double(CLOCKS_PER_SEC) * 1000
            let after = usage()
            print("SHELF_STILL scenario=\(name) seconds=4 cpu_ms=\(elapsed) interrupts=\(after.ri_interrupt_wkups - before.ri_interrupt_wkups) pkg_idle=\(after.ri_pkg_idle_wkups - before.ri_pkg_idle_wkups)")
        }
        var samples = [Double]()
        var fieldCount = 0
        // Two warmups, then seven opens. Construct all controls exactly as in
        // AppDelegate.presentShelf. No forced animation or external screen capture.
        for i in 0..<9 {
            let start = clock()
            let panel = ShelfPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isFloatingPanel = true
            panel.level = .popUpMenu
            panel.animationBehavior = .none
            panel.hasShadow = true
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hidesOnDeactivate = false
            let host = ShelfHostingView(rootView: ShelfView(model: model, width: size.width, height: size.height))
            panel.contentView = ShelfBackdrop(frame: CGRect(origin: .zero, size: size),
                                              configuration: model.shelfAppearance, content: host)
            panel.setFrame(frame, display: true)
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(host)
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            CATransaction.flush()
            let cpu = Double(clock() - start) * 1000 / Double(CLOCKS_PER_SEC)
            if i > 1 { samples.append(cpu) }
            try await Task.sleep(for: .milliseconds(130))
            fieldCount = fields(host)
            XCTAssertGreaterThan(fieldCount, 0)
            if i == 8 { try await stationary("open-static") }
            panel.orderOut(nil)
            try await Task.sleep(for: .milliseconds(60))
        }
        print("SHELF_PRESENT symbols=\(names.count + 2) fields=\(fieldCount) cpu_ms=\(samples.sorted()[3]) samples=\(samples)")
        background.orderOut(nil)
        try await stationary("closed")
    }
}
