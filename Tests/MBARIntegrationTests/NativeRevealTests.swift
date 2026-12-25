import XCTest
import MBARCore
@testable import MBAR

@MainActor final class NativeRevealTests: XCTestCase {
    func testSingleTargetRestoresBeforeReturningAndOnFailure() async throws {
        let reveal = NativeReveal()
        var events: [String] = []
        let result = try await reveal.read(bundle: "A", change: { events.append($0 ?? "restore") }) {
            events.append("capture")
            return 42
        }
        XCTAssertEqual(result, 42)
        XCTAssertEqual(events, ["A", "capture", "restore"])
        do {
            _ = try await reveal.read(bundle: "B", change: { events.append($0 ?? "restore") }) {
                throw CocoaError(.fileReadUnknown)
            }
            XCTFail("Expected capture failure")
        } catch { XCTAssertEqual((error as? CocoaError)?.code, .fileReadUnknown) }
        XCTAssertEqual(events.suffix(2), ["B", "restore"])
        XCTAssertNil(reveal.bundle)
    }

    func testCancelledReadCannotRestoreOverANewerOperation() async throws {
        let reveal = NativeReveal()
        var events: [String] = []
        let set: (String?) -> Void = { events.append($0 ?? "restore") }
        do {
            _ = try await reveal.read(bundle: "A", change: set) {
                reveal.cancel()
                return try await reveal.read(bundle: "B", change: set) { 8 }
            }
            XCTFail("Superseded image must be discarded")
        } catch is CancellationError { }
        XCTAssertEqual(events, ["A", "restore", "B", "restore"])
        XCTAssertNil(reveal.bundle)
    }

    func testCancelDuringAStalledCaptureReleasesBeforeItReturns() async throws {
        let reveal = NativeReveal()
        let started = expectation(description: "Reading")
        let restored = expectation(description: "Hidden again")
        var pending: CheckedContinuation<Int, Never>?
        let task = Task {
            try await reveal.read(bundle: "A", change: { if $0 == nil { restored.fulfill() } }) {
                await withCheckedContinuation { continuation in
                    pending = continuation
                    started.fulfill()
                }
            }
        }
        await fulfillment(of: [started], timeout: 1)
        task.cancel()
        await fulfillment(of: [restored], timeout: 1)
        XCTAssertNil(reveal.bundle)
        pending?.resume(returning: 1)
        do { _ = try await task.value; XCTFail("Cancelled frame must be discarded") }
        catch is CancellationError { }
    }

    func testBulkSuggestionsSkipManualAlwaysHiddenAndAmbiguousItems() throws {
        let states: [IconSourceState] = [.custom, .userSelected, .nativeSnapshot, .verified, .multiple, .stale, .discovering]
        for state in states {
            XCTAssertFalse(NativeReveal.canFill(state: state, category: .automatic, single: true, hasOverride: false))
        }
        XCTAssertFalse(NativeReveal.canFill(state: .missing, category: .always, single: true, hasOverride: false))
        XCTAssertFalse(NativeReveal.canFill(state: .missing, category: .automatic, single: false, hasOverride: false))
        XCTAssertFalse(NativeReveal.canFill(state: .failed, category: .automatic, single: true, hasOverride: true))
        XCTAssertTrue(NativeReveal.canFill(state: .missing, category: .automatic, single: true, hasOverride: false))
        XCTAssertTrue(NativeReveal.canFill(state: .needsSelection, category: .automatic, single: true, hasOverride: false))
    }
}
