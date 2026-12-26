import AppKit
import SwiftUI
import XCTest
@testable import MBAR

final class PermissionAssistantTests: XCTestCase {
    func testTargetIsSpecificToThisApplicationAndAccessibility() throws {
        let url = URL(fileURLWithPath: "/Applications/MBAR.app")
        let target = try XCTUnwrap(PermissionTarget(identifier: "local.qiushan.MBAR", url: url))
        XCTAssertEqual(target.resetArguments, ["reset", "Accessibility", "local.qiushan.MBAR"])
        XCTAssertNil(PermissionTarget(identifier: nil, url: url))
        XCTAssertNil(PermissionTarget(identifier: "another.app", url: url))
        XCTAssertNil(PermissionTarget(identifier: "local.qiushan.MBAR", url: url.deletingPathExtension()))
        XCTAssertNil(PermissionTarget(identifier: "local.qiushan.MBAR", url: URL(string: "https://example.org/MBAR.app")!))
        XCTAssertEqual(PermissionPane.accessibility.url.query, "Privacy_Accessibility")
        XCTAssertEqual(PermissionPane.screenCapture.url.query, "Privacy_ScreenCapture")
    }

    @MainActor func testDragTargetReceivesClicksAndExportsAFileURL() throws {
        _ = NSApplication.shared
        let url = URL(fileURLWithPath: "/Applications/MBAR.app")
        let target = try XCTUnwrap(PermissionTarget(identifier: "local.qiushan.MBAR", url: url))
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        XCTAssertTrue(pasteboard.writeObjects([target.url as NSURL]))
        let exported = try XCTUnwrap(pasteboard.string(forType: .fileURL))
        XCTAssertEqual(URL(string: exported)?.path, url.path)
        func source(_ view: NSView) -> AppFileDrag.Source? {
            if let view = view as? AppFileDrag.Source { return view }
            return view.subviews.lazy.compactMap(source).first
        }
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled,.closable,.utilityWindow], backing: .buffered, defer: false)
        defer { panel.orderOut(nil) }
        let cases: [(PermissionPane, Bool?)] = [(.accessibility, nil), (.accessibility, true),
                                               (.accessibility, false), (.screenCapture, nil)]
        for (pane, state) in cases {
            let guide = PermissionGuide(pane: pane, target: target, resetSucceeded: state, opened: true, check: { false })
            let host = NSHostingView(rootView: guide)
            panel.contentView = host
            panel.setContentSize(host.fittingSize)
            panel.setFrameOrigin(.init(x: -4000, y: -4000))
            panel.orderFrontRegardless()
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            let drag = try XCTUnwrap(source(host))
            XCTAssertEqual(drag.target, target)
            XCTAssertGreaterThan(drag.bounds.width, 250)
            XCTAssertGreaterThan(drag.bounds.height, 70)
            let point = drag.convert(CGPoint(x: 32, y: 41), to: host.superview)
            XCTAssertTrue(host.hitTest(point) === drag)
            XCTAssertTrue(host.bounds.contains(drag.convert(drag.bounds, to: host)))
        }
    }

    @MainActor func testReturningAfterConsentRescansOnlyOnTransition() throws {
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        var trusted = false
        var scans = 0
        let model = AppModel(iconLibrary: IconLibrary(directory: directory), defaults: defaults,
                             isAccessibilityTrusted: { trusted }, scanMenuItems: { finish in
            scans += 1
            finish(MenuSnapshot(items: []))
        })
        model.recheckOnActivation()
        XCTAssertEqual(scans, 0)
        trusted = true
        model.recheckOnActivation()
        model.recheckOnActivation()
        XCTAssertEqual(scans, 1)
        XCTAssertTrue(model.trusted)
        XCTAssertNil(model.error)
    }
}
