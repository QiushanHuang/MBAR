import AppKit
import Combine
import MBARCore
import ScreenCaptureKit
import XCTest
@testable import MBAR

final class ShelfRefreshEfficiencyTests: XCTestCase {
    private func item(_ id: String = "sample", pid: pid_t = getpid(), title: String = "") -> MenuItem {
        MenuItem(id: id, bundle: id, name: id, title: title, pid: pid,
                 element: AXUIElementCreateApplication(pid), frame: nil)
    }

    @MainActor private func withModel(_ run: (AppModel) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: folder.lastPathComponent))
        let library = IconLibrary(directory: folder)
        defer {
            library.shutdown()
            defaults.removePersistentDomain(forName: folder.lastPathComponent)
            try? FileManager.default.removeItem(at: folder)
        }
        let hiding = HidingService(runtime: HidingRuntime(available: { true }, create: { _, done in
            done(nil)
            return NSObject()
        }, release: { _ in }))
        let model = AppModel(hiding: hiding, iconLibrary: library, defaults: defaults, isAccessibilityTrusted: { true })
        model.shelfLiveIcons = true
        model.shelfVisible = { true }
        model.items = [item()]
        model.policy = ShelfPolicy(assignments: ["sample": .automatic])
        try await run(model)
    }

    @MainActor func testIdenticalCropsDoNotPublishOrRebuildTheImageButChangedArtworkDoes() async throws {
        try await withModel { model in
            let cg = try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png())?.cgImage)
            let changed = try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png(.red))?.cgImage)
            var passes = 0
            let done = expectation(description: "Three polls including a change")
            let service = ShelfLiveIcons { items, _ in
                passes += 1
                let icon = try XCTUnwrap(NativeIconQuality.bitmap(passes == 3 ? changed : cg,
                                                                  sourcePointSize: CGSize(width: 16, height: 16)))
                if passes == 3 { done.fulfill() }
                return NativeIconBatch(icons: [items[0].id: icon])
            }
            defer { service.stop(model: model) }
            var published: [NSImage] = []
            var notices = 0
            var invalidations = 0
            let updates = model.objectWillChange.sink { invalidations += 1 }
            let images = model.$liveImages.dropFirst().sink { samples in
                if let image = samples["sample"]?.image { published.append(image) }
            }
            let messages = model.$shelfLiveNotice.dropFirst().sink { _ in notices += 1 }
            defer { images.cancel(); messages.cancel(); updates.cancel() }
            service.start(model: model, display: .zero)
            await fulfillment(of: [done], timeout: 6)
            XCTAssertEqual(published.count, 2, "Only the first frame and changed frame should invalidate SwiftUI")
            XCTAssertEqual(notices, 0, "Do not publish a redundant nil notice")
            XCTAssertEqual(invalidations, 2)
            XCTAssertEqual(published.first?.isTemplate, true)
            XCTAssertEqual(published.last?.isTemplate, false)
        }
    }

    @MainActor func testCancelledCaptureCannotOverwriteTheNextSession() async throws {
        try await withModel { model in
            let cg = try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png())?.cgImage)
            let first = try XCTUnwrap(NativeIconQuality.bitmap(cg))
            let suspended = expectation(description: "Prior session is waiting for capture")
            let resumed = expectation(description: "Prior session has returned")
            var continuation: CheckedContinuation<NativeIconBatch, Never>?
            let service = ShelfLiveIcons { _, display in
                guard display == .zero else { return NativeIconBatch() }
                let batch = await withCheckedContinuation { pending in
                    continuation = pending
                    suspended.fulfill()
                }
                resumed.fulfill()
                return batch
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            await fulfillment(of: [suspended], timeout: 1)
            service.start(model: model, display: CGRect(x: 100, y: 0, width: 100, height: 100))
            continuation?.resume(returning: NativeIconBatch(icons: ["sample": first]))
            await fulfillment(of: [resumed], timeout: 1)
            XCTAssertTrue(model.liveImages.isEmpty)
            XCTAssertNil(model.shelfLiveNotice)
        }
    }

    @MainActor func testConfirmedHiddenItemsSkipGeometryUntilRestored() async throws {
        try await withModel { model in
            model.hideRequested = true
            model.hiding.hide(running: ["sample"], selected: ["sample"], own: "MBAR", hostPID: 1)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            XCTAssertEqual(model.phase, .hidden)
            var checks = 0
            let visible = expectation(description: "Resume sampling once visible")
            let service = ShelfLiveIcons { _, _ in
                checks += 1
                if model.phase == .visible { visible.fulfill() }
                return NativeIconBatch()
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(checks, 0)
            model.hiding.restore()
            await fulfillment(of: [visible], timeout: 1)
            XCTAssertEqual(checks, 1)
        }
    }

    @MainActor func testMenuCallbacksCannotRestartAStoppedOrReopenedSession() async throws {
        try await withModel { model in
            let candidate = item()
            let oldScreen = CGRect(x: 0, y: 0, width: 100, height: 100)
            var displays: [CGRect] = []
            let service = ShelfLiveIcons { _, display in
                displays.append(display)
                return NativeIconBatch()
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: oldScreen)
            let stale = try XCTUnwrap(model.onShelfMenuClosed)
            service.stop(model: model)
            service.start(model: model, display: .zero)
            stale(candidate, { true })
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(displays, [.zero])
        }
    }

    @MainActor func testDeniedAccessIsRetriedOnlyOnReopening() async throws {
        try await withModel { model in
            var attempts = 0
            let service = ShelfLiveIcons { _, _ in
                attempts += 1
                if attempts == 1 {
                    throw NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
                }
                return NativeIconBatch()
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertTrue(model.shelfLivePermissionDenied)
            XCTAssertNotNil(model.shelfLiveNotice)
            model.items = [item()]
            model.onShelfMenuClosed?(item(), { true })
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(attempts, 1)
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(attempts, 2)
            XCTAssertFalse(model.shelfLivePermissionDenied)
            XCTAssertNil(model.shelfLiveNotice)
        }
    }

    @MainActor func testHiddenMetricsStillReadFreshValuesAndReuseOnlyUnchangedArtwork() async throws {
        try await withModel { model in
            model.items = [item(title: "CPU 32%")]
            model.hiding.hide(running: ["sample"], selected: ["sample"], own: "MBAR", hostPID: 1)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            let read = expectation(description: "Read a hidden metric without geometry")
            var title = "CPU 32%"
            var reads = 0
            let status = ShelfStatusText { _ in
                reads += 1
                if reads == 1 { read.fulfill() }
                return title
            }
            let service = ShelfLiveIcons(statusText: status) { _, _ in
                XCTFail("A confirmed hidden reading does not need geometry or capture")
                return NativeIconBatch()
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            await fulfillment(of: [read], timeout: 1)
            let first = try XCTUnwrap(model.liveImages["sample"])
            let unchanged = await status.samples(for: model.items, library: model.iconLibrary, previous: model.liveImages)
            XCTAssertTrue(first.image === unchanged["sample"]?.image)
            title = "CPU 33%"
            let changed = await status.samples(for: model.items, library: model.iconLibrary, previous: model.liveImages)
            XCTAssertFalse(first.image === changed["sample"]?.image)
            XCTAssertEqual(changed["sample"]?.value, title)
            title = "unrecognized"
            let stale = await status.samples(for: model.items, library: model.iconLibrary, previous: changed)
            XCTAssertTrue(stale.isEmpty)
            XCTAssertEqual(reads, 4)
        }
    }

    @MainActor func testAnEmptyShelfWaitsForTheFirstCandidateAndCanBeStopped() async throws {
        try await withModel { model in
            let candidate = item()
            model.items = []
            var requests = 0
            let woke = expectation(description: "First candidate sampled without a five-second delay")
            let service = ShelfLiveIcons { items, _ in
                requests += 1
                XCTAssertEqual(items.map(\.id), [candidate.id])
                woke.fulfill()
                return NativeIconBatch()
            }
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(requests, 0)
            model.items = [candidate]
            await fulfillment(of: [woke], timeout: 1)
            service.stop(model: model)
            model.items = []
            service.start(model: model, display: .zero)
            try await Task.sleep(for: .milliseconds(50))
            service.stop(model: model)
            model.items = [candidate]
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertEqual(requests, 1)
        }
    }

    @MainActor func testAReplacedApplicationCannotPublishLateNativeArtwork() async throws {
        try await withModel { model in
            let cg = try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png())?.cgImage)
            let icon = try XCTUnwrap(NativeIconQuality.bitmap(cg))
            let sampled = expectation(description: "Application restarted during sampling")
            let service = ShelfLiveIcons { [self] items, _ in
                model.items = [item(pid: getpid() + 1)]
                sampled.fulfill()
                return NativeIconBatch(icons: [items[0].id: icon])
            }
            defer { service.stop(model: model) }
            service.start(model: model, display: .zero)
            await fulfillment(of: [sampled], timeout: 1)
            XCTAssertTrue(model.liveImages.isEmpty)
        }
    }

    @MainActor func testBitmapReuseHonorsIdentityAndAnExplicitModeOverride() throws {
        let cg = try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png(.black))?.cgImage)
        let icon = try XCTUnwrap(NativeIconQuality.bitmap(cg))
        let candidate = item()
        let first = ShelfLiveImage.native(icon, mode: .template, item: candidate, previous: nil)
        let same = ShelfLiveImage.native(icon, mode: .template, item: candidate, previous: first)
        let otherMode = ShelfLiveImage.native(icon, mode: .original, item: candidate, previous: first)
        let relaunched = ShelfLiveImage.native(icon, mode: .template, item: item(pid: getpid() + 1), previous: first)
        XCTAssertTrue(same.image === first.image)
        XCTAssertFalse(otherMode.image === first.image)
        XCTAssertFalse(otherMode.image.isTemplate)
        XCTAssertTrue(first.image.isTemplate)
        XCTAssertFalse(relaunched.image === first.image)
        XCTAssertEqual(first.image.size.height, ShelfMetrics.referenceIconHeight)
    }

    /// Synthetic post-capture work only. Compare the old PNG path against
    /// live bitmaps on identical crops. No desktop, AX or screen recording.
    @MainActor func testLiveCropBenchmark() throws {
        guard ProcessInfo.processInfo.environment["MBAR_BENCH_LIVE"] == "1" else { return }
        let icons = try [NSColor.black, NSColor.red].map { color in
            try XCTUnwrap(NSBitmapImageRep(data: IconLibraryTests().png(color))?.cgImage)
        }
        let items = (0..<10).map { item(String($0)) }
        let size = CGSize(width: 16, height: 16)
        @MainActor func batch(changing: Bool, live: Bool) throws -> (ms: Double, images: Int) {
            var previous = [ShelfLiveImage?](repeating: nil, count: items.count)
            var created = 0
            let start = clock()
            for pass in 0..<12 {
                let cg = icons[changing ? pass % 2 : 0]
                for (index, candidate) in items.enumerated() {
                    let current: ShelfLiveImage
                    if live {
                        let bitmap = try XCTUnwrap(NativeIconQuality.bitmap(cg, sourcePointSize: size))
                        current = .native(bitmap, mode: bitmap.mode, item: candidate, previous: previous[index])
                    } else {
                        let snapshot = try XCTUnwrap(NativeIconQuality.prepare(cg, sourcePointSize: size))
                        let image = try XCTUnwrap(IconLibrary.image(snapshot.image.png, mode: snapshot.mode, pointSize: snapshot.pointSize))
                        current = ShelfLiveImage(image, item: candidate, source: "可见原生图标 · 定期刷新")
                    }
                    if current.image !== previous[index]?.image { created += 1 }
                    previous[index] = current
                }
            }
            return (Double(clock() - start) * 1000 / Double(CLOCKS_PER_SEC), created)
        }
        for changing in [false, true] {
            for live in [false, true] {
                _ = try batch(changing: changing, live: live)
                let runs = try (0..<5).map { _ in try batch(changing: changing, live: live) }
                let times = runs.map(\.ms)
                let count = live && !changing ? 10 : 120
                XCTAssertTrue(runs.allSatisfy { $0.images == count })
                print("SHELF_LIVE pixels=\(icons[0].width)x\(icons[0].height) crops=120 changing=\(changing) live=\(live) images=\(count) cpu_ms=\(times.sorted()[2]) samples=\(times)")
            }
        }
    }
}
