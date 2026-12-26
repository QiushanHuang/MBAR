import AppKit
import MBARCore
import SwiftUI
import XCTest
@testable import MBAR

@MainActor final class AppRelauncherTests: XCTestCase {
    func testQuitFromTheSystemDoesNotStartAnotherCopy() async {
        let restart = AppRelauncher(terminate: { XCTFail() }, launch: { _ in XCTFail() })
        XCTAssertEqual(restart.shouldTerminate(), .terminateNow)
    }

    func testRepeatedRestartWaitsForDelegateApprovalAndLaunchesOnlyOnce() async {
        var events: [String] = []
        let restart = AppRelauncher(terminate: { events.append("quit") }, launch: { events.append($0) })
        restart.restart(iconBundle: "demo.icon") { _ in XCTFail() }
        restart.restart(iconBundle: "second.icon") { _ in XCTFail() }
        XCTAssertEqual(events, ["quit"])
        XCTAssertEqual(restart.shouldTerminate(), .terminateNow)
        XCTAssertEqual(restart.shouldTerminate(), .terminateNow)
        XCTAssertEqual(events, ["quit", "demo.icon"])
    }

    func testFailedLaunchKeepsOldAppAliveAndCanRetry() async {
        var attempts = 0
        var problem: String?
        let restart = AppRelauncher(terminate: {}, launch: { _ in
            attempts += 1
            if attempts == 1 { throw CocoaError(.executableNotLoadable) }
        })
        restart.restart(iconBundle: "demo.icon") { problem = $0 }
        XCTAssertEqual(restart.shouldTerminate(), .terminateCancel)
        XCTAssertNotNil(problem)
        restart.restart(iconBundle: "demo.icon") { _ in XCTFail() }
        XCTAssertEqual(restart.shouldTerminate(), .terminateNow)
        XCTAssertEqual(attempts, 2)
    }

    func testModalVetoDoesNotStartAChildOrHijackALaterQuit() async throws {
        var failure: String?
        let restart = AppRelauncher(terminate: {}, launch: { _ in XCTFail("No launch after veto") })
        restart.restart(iconBundle: "demo.icon") { failure = $0 }
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertEqual(failure, L("restart.blocked"))
        XCTAssertEqual(restart.shouldTerminate(), .terminateNow)
    }

    func testOnlyOurCurrentSheetChangesItsTerminationPolicyAndDraftsRemainProtected() async throws {
        _ = NSApplication.shared
        let window = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.preventsApplicationTerminationWhenModal = true
        let anchor = CaptureSheetTermination.Anchor(frame: .zero)
        window.contentView = anchor
        anchor.protectsEdits = false
        XCTAssertFalse(window.preventsApplicationTerminationWhenModal)
        anchor.protectsEdits = true
        XCTAssertTrue(window.preventsApplicationTerminationWhenModal)
        anchor.protectsEdits = false
        anchor.restore()
        XCTAssertTrue(window.preventsApplicationTerminationWhenModal)
    }

    func testBatchCaptureWindowAlsoAllowsSystemPermissionRestart() async throws {
        _ = NSApplication.shared
        let id = "MBAR.BatchQuitTest." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let model = AppModel(iconLibrary: IconLibrary(directory: root), defaults: defaults,
                             isAccessibilityTrusted: { true })
        let window = NSWindow(contentRect: .init(x: -6000, y: -6000, width: 640, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let sheet = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        defer {
            window.endSheet(sheet)
            window.orderOut(nil)
            model.shutdown()
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }
        window.orderFrontRegardless()
        sheet.contentView = NSHostingView(rootView: NativeFillView(model: model))
        window.beginSheet(sheet, completionHandler: nil)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(sheet.preventsApplicationTerminationWhenModal)
    }
}
