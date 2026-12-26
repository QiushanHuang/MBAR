import AppKit
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MBAR

@MainActor final class CaptureGuideTests: XCTestCase {
    private var denied: NSError {
        NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
    }

    func testSingleDenialShowsGuideOnceAndManualReopenIsAvailable() async {
        var opened: [UUID] = [], closed: [UUID] = []
        let guide = CaptureGuideSession(present: { opened.append($0) }, dismiss: { closed.append($0) })
        XCTAssertFalse(guide.required)
        XCTAssertTrue(guide.report(denied))
        XCTAssertTrue(guide.required)
        XCTAssertEqual(opened.count, 1)
        XCTAssertTrue(guide.report(denied))
        XCTAssertEqual(opened.count, 1, "Retry must not repeatedly switch to System Settings")
        guide.reopen()
        XCTAssertEqual(opened.count, 2)
        XCTAssertEqual(opened.first, opened.last)
        guide.finish()
        XCTAssertFalse(guide.required)
        XCTAssertEqual(closed, Array(opened.prefix(1)))
        guide.finish()
        XCTAssertEqual(closed.count, 1)
        XCTAssertTrue(guide.report(denied))
        XCTAssertEqual(opened.count, 3)
    }

    func testCancelledAndOrdinaryErrorsDoNotShowRecordingSettings() async {
        var opened = 0
        let guide = CaptureGuideSession(present: { _ in opened += 1 }, dismiss: { _ in })
        XCTAssertFalse(guide.report(CancellationError()))
        XCTAssertFalse(guide.report(CocoaError(.fileReadUnknown)))
        XCTAssertFalse(guide.required)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return guide.report(denied)
        }
        let result = await task.value
        XCTAssertFalse(result)
        XCTAssertFalse(guide.required)
        XCTAssertEqual(opened, 0)
    }

    func testIndependentWindowsRetainOwnershipAndWrappedDenialsAreRecognized() async {
        var opened: [UUID] = [], closed: [UUID] = []
        func makeSession() -> CaptureGuideSession {
            CaptureGuideSession(present: { opened.append($0) }, dismiss: { closed.append($0) })
        }
        let first = makeSession(), second = makeSession()
        let wrapped = NSError(domain: "MBAR", code: 1, userInfo: [NSUnderlyingErrorKey: denied])
        XCTAssertTrue(first.report(wrapped))
        XCTAssertTrue(second.report(denied))
        XCTAssertEqual(Set(opened).count, 2)
        first.finish()
        XCTAssertEqual(closed, Array(opened.prefix(1)))
        XCTAssertTrue(second.required)
        XCTAssertFalse(second.report(CocoaError(.fileReadUnknown)))
        XCTAssertFalse(second.required)
        XCTAssertEqual(closed, opened)
    }

    func testRecordingWindowPointsAtTheCorrectPaneAndOnlyItsOwnerCanCloseIt() async throws {
        _ = NSApplication.shared
        let target = try XCTUnwrap(PermissionTarget(identifier: PermissionTarget.identifier,
                                                      url: URL(fileURLWithPath: "/Applications/MBAR.app")))
        var opened: [URL] = []
        var allowed = false
        let assistant = PermissionAssistant(target: { target }, open: { opened.append($0); return true },
                                            allowed: { _ in allowed })
        let first = UUID(), second = UUID()
        assistant.show(.screenCapture, request: first)
        defer { assistant.panel?.close() }
        let panel = try XCTUnwrap(assistant.panel)
        panel.setFrameOrigin(.init(x: -4000, y: -4000))
        XCTAssertTrue(panel.isFloatingPanel)
        XCTAssertTrue(panel.worksWhenModal)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(opened, [PermissionPane.screenCapture.url])
        let firstView = try XCTUnwrap(panel.contentView as? NSHostingView<PermissionGuide>)
        XCTAssertEqual(firstView.rootView.target, target)
        XCTAssertFalse(firstView.rootView.check())
        assistant.show(.screenCapture, request: second)
        XCTAssertTrue(panel === assistant.panel)
        assistant.dismissScreenGuide(for: first)
        XCTAssertTrue(panel.isVisible)
        allowed = true
        let view = try XCTUnwrap(panel.contentView as? NSHostingView<PermissionGuide>)
        XCTAssertTrue(view.rootView.check())
        XCTAssertFalse(panel.isVisible)
        XCTAssertNil(assistant.panel)
    }

    func testInlineCardHitTestsAcrossTheFileDragArea() async throws {
        _ = NSApplication.shared
        let target = try XCTUnwrap(PermissionTarget(identifier: PermissionTarget.identifier,
                                                      url: URL(fileURLWithPath: "/Applications/MBAR.app")))
        let host = NSHostingView(rootView: PermissionFileCard(pane: .screenCapture, target: target, compact: true)
            .frame(width: 436))
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        defer { panel.orderOut(nil) }
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        panel.setFrameOrigin(.init(x: -4000, y: -4000))
        panel.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        for x in [22, 200, 412] {
            let hit = host.hitTest(host.convert(.init(x: CGFloat(x), y: host.bounds.midY), to: host.superview))
            let drag = try XCTUnwrap(hit as? AppFileDrag.Source)
            XCTAssertEqual(drag.target, target)
        }
    }
}
