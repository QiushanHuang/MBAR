import XCTest
import Darwin
@testable import MBARCore

final class AppRelaunchTests: XCTestCase {
    func testOnlyValidExplicitRelaunchArgumentsAreAccepted() {
        let request = AppRelaunchRequest(arguments: ["MBAR", "--relaunch-parent", "123", "--reopen-icon-settings", "com.example.app"])
        XCTAssertEqual(request?.parentPID, 123)
        XCTAssertEqual(request?.iconBundle, "com.example.app")
        XCTAssertNil(AppRelaunchRequest(arguments: ["MBAR", "--relaunch-parent", "0"]))
        XCTAssertNil(AppRelaunchRequest(arguments: ["MBAR", "--relaunch-parent", "2147483648"]))
        XCTAssertNil(AppRelaunchRequest(arguments: ["MBAR", "--relaunch-parent", "123", "--reopen-icon-settings", "../somewhere"]))
        XCTAssertNil(AppRelaunchRequest(arguments: ["MBAR"]))
    }
    func testWaitsForARealParentAndDeclinesItsOwnPID() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["0.2"]
        try child.run()
        let request = try XCTUnwrap(AppRelaunchRequest(arguments: ["--relaunch-parent", String(child.processIdentifier)]))
        XCTAssertFalse(request.waitForParent(timeout: 0))
        child.waitUntilExit()
        XCTAssertTrue(request.waitForParent(timeout: 1))
        let same = try XCTUnwrap(AppRelaunchRequest(arguments: ["--relaunch-parent", String(getpid())]))
        XCTAssertFalse(same.waitForParent(timeout: 0.01))
    }
}
