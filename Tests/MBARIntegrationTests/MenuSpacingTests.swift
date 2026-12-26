import Foundation
import MBARCore
import XCTest
@testable import MBAR

final class MenuSpacingTests: XCTestCase {
    func testDraftSeparatesUnlessLinkedAndKeepsLegacyPresets() {
        XCTAssertEqual(ShelfSpacing(rawValue: "compact")?.points, 1)
        XCTAssertEqual(ShelfSpacing(rawValue: "standard")?.points, 4)
        XCTAssertEqual(ShelfSpacing(rawValue: "roomy")?.points, 9)
        XCTAssertNil(ShelfSpacing(rawValue: "-1"))
        XCTAssertNil(ShelfSpacing(rawValue: "50"))
        for spacing in ShelfSpacing.allCases {
            XCTAssertEqual(ShelfSpacing(rawValue: spacing.rawValue), spacing)
        }
        let snapshot = MenuSpacingSnapshot(host: .init(), inherited: .init())
        var d = SpacingDraft(shelf: .compact, linked: true, snapshot: snapshot)
        XCTAssertFalse(d.linked)
        d.setShelf(7)
        XCTAssertFalse(d.changesMenu(snapshot))
        XCTAssertEqual(d.menu, 16)
        d.link(true)
        XCTAssertTrue(d.changesMenu(snapshot))
        XCTAssertEqual(d.menu, 7)
        d.setMenu(24)
        XCTAssertEqual(d.shelf, 24)
        d.setShelf(0)
        XCTAssertEqual(d.menu, 0)
        d.link(false)
        d.setMenu(13)
        XCTAssertEqual(d.shelf, 0)
        XCTAssertEqual(d.menu, 13)
    }

    func testActualPreferencesAPIInIsolatedDomainAndExactUndoAcrossLaunches() async throws {
        // Never call the real global preferences domain in tests.
        let id = "local.test.MBAR.spacing." + UUID().uuidString
        let backend = HostSpacingPreferences(domain: id)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let record = directory.appendingPathComponent("undo.plist")
        defer {
            try? backend.write(.init())
            UserDefaults.standard.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: directory)
        }
        let inherited = UserDefaults(suiteName: id)!
        inherited.set(6, forKey: HostSpacingPreferences.paddingKey)
        inherited.synchronize()
        try backend.write(.init(spacing: 11, padding: nil))
        let service = MenuBarSpacingService(record: record, backend: backend)
        let start = try await service.status()
        XCTAssertEqual(start.snapshot.host, .init(spacing: 11, padding: nil))
        XCTAssertEqual(start.snapshot.effective, .init(spacing: 11, padding: 6))
        let first = try await service.apply(0, expected: start.snapshot)
        XCTAssertEqual(first.snapshot.host, .uniform(0))
        let second = try await service.apply(22, expected: first.snapshot)
        XCTAssertEqual(second.original, start.snapshot.host)
        let reopened = MenuBarSpacingService(record: record, backend: backend)
        let restored = try await reopened.apply(nil, expected: second.snapshot)
        XCTAssertEqual(restored.snapshot, start.snapshot)
        XCTAssertNil(restored.original)
    }

    private final class Fake: MenuSpacingBackend, @unchecked Sendable {
        var host = MenuSpacingValues()
        var failNext = false
        func read() throws -> MenuSpacingSnapshot { .init(host: host, inherited: .init()) }
        func write(_ values: MenuSpacingValues) throws {
            host.spacing = values.spacing
            if failNext { failNext = false; throw MenuSpacingError.unconfirmed }
            host.padding = values.padding
        }
    }

    func testConflictAndInvalidInputProtectExternalEdits() async throws {
        let backend = Fake()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let service = MenuBarSpacingService(record: dir.appendingPathComponent("undo.plist"), backend: backend)
        let initial = try backend.read()
        do { _ = try await service.apply(25, expected: initial); XCTFail("accepted an invalid gap") }
        catch { XCTAssertEqual(error as? MenuSpacingError, .invalid) }
        let applied = try await service.apply(4, expected: initial)
        backend.host.padding = 9
        do { _ = try await service.apply(nil, expected: applied.snapshot); XCTFail("overwrote an external edit") }
        catch { XCTAssertEqual(error as? MenuSpacingError, .conflict) }
        let current = try await service.status()
        XCTAssertNil(current.original)
        XCTAssertEqual(current.snapshot.host, .init(spacing: 4, padding: 9))
    }

    func testPartialWriteRollsBackAndKeepsTheOriginalForRecovery() async throws {
        let backend = Fake()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let service = MenuBarSpacingService(record: dir.appendingPathComponent("undo.plist"), backend: backend)
        let initial = try backend.read()
        let first = try await service.apply(6, expected: initial)
        backend.failNext = true
        do { _ = try await service.apply(12, expected: first.snapshot); XCTFail("partial write reported as success") }
        catch { XCTAssertEqual(error as? MenuSpacingError, .unconfirmed) }
        let current = try await service.status()
        XCTAssertEqual(current.snapshot, first.snapshot)
        XCTAssertEqual(current.original, initial.host)
    }
}
