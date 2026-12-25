import XCTest
@testable import MBARCore
final class MenuLifetimeTests: XCTestCase {
    func testClosingSubmenuDoesNotHideWhileMainMenuIsStillOpen() {
        var session = MenuLifetime()
        session.opened(); session.opened()
        XCTAssertFalse(session.closed())
        XCTAssertEqual(session.depth, 1)
        XCTAssertTrue(session.closed())
        XCTAssertEqual(session.depth, 0)
    }
    func testUnmatchedOrDuplicateCloseNeverTriggersRehide() {
        var session = MenuLifetime()
        XCTAssertFalse(session.closed())
        session.opened()
        XCTAssertTrue(session.closed())
        XCTAssertFalse(session.closed())
    }
    func testReopeningBeforeRehideInvalidatesTheFirstCloseEvenAfterAnotherClose() {
        var session = MenuLifetime()
        session.opened()
        XCTAssertTrue(session.closed())
        let firstClose = session
        session.opened()
        XCTAssertNotEqual(session, firstClose)
        session.opened()
        XCTAssertFalse(session.closed())
        XCTAssertTrue(session.closed())
        XCTAssertNotEqual(session, firstClose)
        let latestClose = session
        XCTAssertFalse(session.closed())
        XCTAssertEqual(session, latestClose)
    }
}
