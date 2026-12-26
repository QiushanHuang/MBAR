import AppKit
import ApplicationServices
import Combine
import MBARCore

struct ShelfLiveImage: Equatable {
    let image: NSImage
    let pid: pid_t
    let element: AXUIElement
    var source: String
    let value: String?
    let bitmap: NativeIconBitmap?
    let statusGlyph: NSImage?

    init(_ image: NSImage, item: MenuItem, source: String, value: String? = nil,
         bitmap: NativeIconBitmap? = nil, statusGlyph: NSImage? = nil) {
        self.value = value
        self.image = image
        pid = item.pid
        element = item.element
        self.source = source
        self.bitmap = bitmap
        self.statusGlyph = statusGlyph
    }

    func belongs(to item: MenuItem) -> Bool {
        pid == item.pid && CFEqual(element, item.element)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.image === rhs.image && lhs.pid == rhs.pid && CFEqual(lhs.element, rhs.element)
            && lhs.source == rhs.source && lhs.value == rhs.value
    }

    @MainActor static func native(_ bitmap: NativeIconBitmap, mode: IconDisplayMode,
                                  item: MenuItem, previous: Self?) -> Self {
        let source = "可见原生图标 · 定期刷新"
        if var previous, previous.belongs(to: item), previous.image.isTemplate == (mode == .template),
           previous.bitmap == bitmap {
            previous.source = source
            return previous
        }
        let pixels = CGSize(width: bitmap.image.width, height: bitmap.image.height)
        let factor = min(1, ShelfMetrics.referenceIconHeight / pixels.height)
        let size = bitmap.pointSize ?? CGSize(width: pixels.width * factor, height: pixels.height * factor)
        let image = NSImage(cgImage: bitmap.image, size: size)
        image.isTemplate = mode == .template
        return Self(image, item: item, source: source, bitmap: bitmap)
    }
}

@MainActor final class ShelfLiveIcons {
    private var task: Task<Void, Never>?
    private var session = 0
    typealias Sample = @MainActor ([MenuItem], CGRect) async throws -> NativeIconBatch
    private let sample: Sample
    private let statusText: ShelfStatusText
    private var lastOpened: [String: ShelfLiveImage] = [:]

    init(statusText: ShelfStatusText? = nil, sample: Sample? = nil) {
        self.statusText = statusText ?? ShelfStatusText()
        self.sample = sample ?? Self.nativeSampler()
    }

    static func nativeSampler() -> Sample {
        // Passive AX reads must not queue ahead of an explicit menu click.
        let discovery = MenuDiscovery()
        return { items, display in
            try await NativeIconCapture.sample(items, frames: {
                await discovery.visibleFrames($0, display: display)
            }, capture: { await IconCapture().capture($0, purpose: .live) })
        }
    }

    func stop(model: AppModel) {
        session += 1
        task?.cancel()
        task = nil
        lastOpened.removeAll()
        model.onShelfMenuClosed = nil
        model.replaceLiveImages([:])
    }

    func start(model: AppModel, display: CGRect) {
        stop(model: model)
        if model.shelfLiveNotice != nil { model.shelfLiveNotice = nil }
        if model.shelfLivePermissionDenied { model.shelfLivePermissionDenied = false }
        guard model.shelfLiveIcons else { return }
        model.onShelfMenuClosed = { [weak self, weak model, session] item, stillClosed in
            guard let self, self.session == session, let model, self.canRefresh(item, in: model), stillClosed() else { return }
            // Temporary visibility can last only 300 ms. Interrupt the polling
            // sleep without changing the system layout or delaying re-hiding.
            self.task?.cancel()
            self.task = Task {
                if stillClosed(), self.canRefresh(item, in: model) {
                    let samples = await self.readNative([item], model: model, display: display)
                    guard !Task.isCancelled else { return }
                    if stillClosed(), self.canRefresh(item, in: model), var snapshot = samples[item.id] {
                        snapshot.source = "菜单关闭时的原生快照"
                        self.lastOpened[item.id] = snapshot
                        if model.liveImages[item.id] != snapshot {
                            var updated = model.liveImages
                            updated[item.id] = snapshot
                            model.replaceLiveImages(updated)
                        }
                    }
                }
                // Give the next full poll its usual interval. Otherwise the same
                // menu-bar strip would be read twice in quick succession.
                do { try await Task.sleep(for: .seconds(2)) }
                catch { return }
                await self.poll(model: model, display: display)
            }
        }
        task = Task { await self.poll(model: model, display: display) }
    }

    private func canRefresh(_ item: MenuItem, in model: AppModel) -> Bool {
        model.shelfLiveIcons && model.shelfVisible?() == true && !model.shelfLivePermissionDenied
            && model.shelfLiveEligible(item) && model.collected.contains {
                $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element)
            }
    }

    private func readNative(_ items: [MenuItem], model: AppModel, display: CGRect) async -> [String: ShelfLiveImage] {
        guard !items.isEmpty, !model.shelfLivePermissionDenied, !Task.isCancelled else { return [:] }
        do {
            let captures = try await sample(items, display)
            try Task.checkCancellation()
            var samples: [String: ShelfLiveImage] = [:]
            for item in items where model.shelfLiveEligible(item) {
                guard let prepared = captures.icons[item.id] else { continue }
                let mapping = model.iconLibrary.savedMapping(for: item)
                let mode = mapping?.origin == .nativeSnapshot ? mapping?.mode ?? prepared.mode : prepared.mode
                samples[item.id] = .native(prepared, mode: mode, item: item, previous: model.liveImages[item.id])
            }
            if model.shelfLiveNotice != nil { model.shelfLiveNotice = nil }
            return samples
        } catch {
            guard !Task.isCancelled else { return [:] }
            let denied = ScreenCaptureAccess.isPermissionDenied(error)
            if model.shelfLivePermissionDenied != denied { model.shelfLivePermissionDenied = denied }
            let notice = denied
                ? "请允许屏幕录制，然后重新打开下拉栏以刷新原生图标。"
                : "原生图标读取失败，稍后自动重试。"
            if model.shelfLiveNotice != notice { model.shelfLiveNotice = notice }
            return [:]
        }
    }

    private func poll(model: AppModel, display: CGRect) async {
        while !Task.isCancelled && model.shelfLiveIcons && model.shelfVisible?() == true {
            let items = model.collected.filter(model.shelfLiveEligible)
            let native = model.shelfLivePermissionDenied ? [] : items.filter { !model.hiding.isConfirmedHidden($0.bundle) }
            if native.isEmpty && !items.contains(where: { ShelfStatusText.canRead($0, library: model.iconLibrary) }) {
                // No AX query or screenshot could supply a frame. Resume on a
                // category, app, icon or visibility change instead of a timer.
                publish([:], current: items, model: model)
                if !model.shelfLivePermissionDenied && model.shelfLiveNotice != nil { model.shelfLiveNotice = nil }
                let changes = Publishers.Merge5(
                    model.$iconRecipes.dropFirst().map { _ in () },
                    model.$items.dropFirst().map { _ in () },
                    model.$policy.dropFirst().map { _ in () },
                    model.$phase.dropFirst().map { _ in () },
                    model.iconLibrary.objectWillChange
                )
                for await _ in changes.values { break }
                continue
            }
            var samples = await readNative(native, model: model, display: display)
            guard !Task.isCancelled, model.shelfLiveIcons, model.shelfVisible?() == true else { return }
            let remaining = items.filter { samples[$0.id] == nil }
            let statusSamples = await statusText.samples(for: remaining, library: model.iconLibrary,
                                                         previous: model.liveImages)
            guard !Task.isCancelled, model.shelfLiveIcons, model.shelfVisible?() == true else { return }
            samples.merge(statusSamples) { native, _ in native }
            publish(samples, current: model.collected.filter(model.shelfLiveEligible), model: model)
            if !native.isEmpty && model.shelfLivePermissionDenied
                && !remaining.contains(where: { ShelfStatusText.canRead($0, library: model.iconLibrary) }) { continue }
            do { try await Task.sleep(for: samples.isEmpty ? .seconds(5) : .seconds(2)) }
            catch { return }
        }
    }

    private func publish(_ samples: [String: ShelfLiveImage], current: [MenuItem], model: AppModel) {
        // Revalidate after suspension. An app can relaunch with the same item
        // identifier while sampling, or the user can choose a manual icon.
        var result: [String: ShelfLiveImage] = [:], retained: [String: ShelfLiveImage] = [:]
        for item in current {
            let id = item.id
            if let snapshot = lastOpened[id], snapshot.belongs(to: item) {
                retained[id] = snapshot
                result[id] = snapshot
            }
            guard var sample = samples[id], sample.belongs(to: item) else { continue }
            result[id] = sample
            if retained[id] != nil, sample.bitmap != nil {
                sample.source = "最近可见的原生快照"
                retained[id] = sample
            }
        }
        lastOpened = retained
        if result != model.liveImages { model.replaceLiveImages(result) }
    }
}
