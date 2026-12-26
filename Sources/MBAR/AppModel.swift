import AppKit
import SwiftUI
import ApplicationServices
import MBARCore

@MainActor final class AppModel: ObservableObject {
    @Published private(set) var language: AppLanguage
    var onLanguageChanged: (() -> Void)?

    func selectLanguage(_ choice: AppLanguage) {
        let old = AppLanguage.current
        guard choice != language || choice.resolved != old else { return }
        if choice == .system { defaults.removeObject(forKey: AppLanguage.preferenceKey) }
        else { defaults.set(choice.rawValue, forKey: AppLanguage.preferenceKey) }
        choice.activate()
        language = choice
        guard old != AppLanguage.current else { return }
        // Only translate MBAR's own fixed notices. Preserve system errors,
        // user labels and app-provided values exactly as received.
        func translated(_ notice: String?) -> String? {
            guard let notice, let key = old.catalog.first(where: { $0.value == notice })?.key else { return notice }
            return L(key)
        }
        error = translated(error)
        scanFailure = translated(scanFailure)
        layoutNotice = translated(layoutNotice)
        shelfLiveNotice = translated(shelfLiveNotice)
        iconLibrary.invalidateLocalizedMetadata()
        onLanguageChanged?()
    }

    @Published var items: [MenuItem] = [] {
        didSet {
            let grouped = Dictionary(grouping: items, by: \.bundle)
            singleItemBundles = Set(grouped.compactMap { $0.value.count == 1 ? $0.key : nil })
            groups = grouped.map { (bundle: $0.key, items: $0.value) }.sorted {
                let result = ($0.items.first?.name ?? "").localizedStandardCompare($1.items.first?.name ?? "")
                return result == .orderedSame ? $0.bundle < $1.bundle : result == .orderedAscending
            }
            if !toggledApps.isEmpty {
                toggledApps = toggledApps.filter { key, pid in grouped[key]?.first?.pid == pid }
            }
            cachedCollection = nil
            appIcons = appIcons.filter { bundle, entry in grouped[bundle]?.first?.pid == entry.pid }
        }
    }
    private var singleItemBundles: Set<String> = []
    @Published var policy: ShelfPolicy { didSet { cachedCollection = nil } }
    @Published var trusted: Bool
    @Published var refreshing = false
    @Published var hideRequested: Bool
    private(set) var status = L("model.chooseWhereEachAppAppears")
    @Published var error: String?
    @Published var phase: VisibilityState.Phase = .visible
    @Published var previews: [String: NSImage] = [:]
    @Published private(set) var liveImages: [String: ShelfLiveImage] = [:]
    @Published var shelfLiveNotice: String?
    @Published var shelfLivePermissionDenied = false
    private struct IconDiagnostics: Equatable {
        var requested: [String]
        var sources: [String: String]
        var failures: [String: String]
    }
    private var lastDiagnostics: IconDiagnostics?
    private static let diagnosticDate = ISO8601DateFormatter()
    @Published private(set) var shelfLock: ShelfLockPolicy {
        didSet { if oldValue.isLocked != shelfLock.isLocked { onShelfLockChanged?() } }
    }
    var onShelfLockChanged: (() -> Void)?
    @Published private var storedIconScale: Double
    @Published private var itemStyles: [String: ShelfItemStyle]

    @Published private(set) var iconRecipes: [String: IconRecipe] = [:]
    private(set) lazy var workshopLibrary = IconStudioLibrary(defaults: defaults)
    @Published private var toggledApps: [String: pid_t] = [:]

    func saveRecipe(_ recipe: IconRecipe?, bundle: String) throws {
        guard !bundle.isEmpty else { throw IconRecipe.Invalid(L("model.invalidAppIdentifier")) }
        if let recipe {
            try WorkshopArtwork.validate(recipe, bundle: bundle, source: iconLibrary.entry(bundle).image)
        }
        var stored = defaults.dictionary(forKey: "shelfIconRecipes") ?? [:]
        if let recipe { stored[bundle] = try JSONEncoder().encode(recipe) }
        else { stored.removeValue(forKey: bundle) }
        defaults.set(stored, forKey: "shelfIconRecipes")
        iconRecipes[bundle] = recipe
        toggledApps.removeValue(forKey: bundle)
        updateLiveReveal()
        onShelfContentChanged?()
    }

    func isLocallyOn(_ item: MenuItem) -> Bool { toggledApps[item.bundle] == item.pid }

    func recordRecipeClick(_ item: MenuItem, right: Bool, success: Bool, expected: IconRecipe?) {
        guard success, !right, let expected, expected.state == .toggle,
              iconRecipes[item.bundle] == expected,
              items.contains(where: { $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element) })
        else { return }
        toggledApps[item.bundle] = isLocallyOn(item) ? nil : item.pid
    }

    func itemStyle(_ bundle: String) -> ShelfItemStyle { itemStyles[bundle] ?? .init() }
    func setItemStyle(_ style: ShelfItemStyle, for bundle: String) {
        guard !bundle.isEmpty else { return }
        let value = style.normalized
        let previous = itemStyle(bundle)
        var next = itemStyles
        next[bundle] = value.isInherited ? nil : value
        guard next != itemStyles, let data = try? JSONEncoder().encode(next) else { return }
        itemStyles = next
        defaults.set(data, forKey: "shelfItemStyles")
        if value.scale != previous.scale { onShelfContentChanged?() }
    }

    func iconScale(for item: MenuItem) -> Double { itemStyles[item.bundle]?.scale ?? shelfIconScale }

    var shelfIconScale: Double {
        get { storedIconScale }
        set {
            let scale = ShelfIconScale.normalized(newValue)
            guard scale != storedIconScale else { return }
            storedIconScale = scale
            defaults.set(scale, forKey: "shelfIconScale")
            onShelfContentChanged?()
        }
    }
    let menuSpacing: MenuBarSpacingService
    @Published var linkSpacing: Bool {
        didSet {
            if linkSpacing != oldValue { defaults.set(linkSpacing, forKey: "linkSpacing") }
        }
    }
    @Published var shelfSpacing: ShelfSpacing {
        didSet {
            guard oldValue != shelfSpacing else { return }
            defaults.set(shelfSpacing.rawValue, forKey: "shelfSpacing")
            onShelfContentChanged?()
        }
    }
    @Published var shelfToolsSide: ShelfToolsSide {
        didSet {
            guard oldValue != shelfToolsSide else { return }
            defaults.set(shelfToolsSide.rawValue, forKey: "shelfToolsSide")
            onShelfContentChanged?()
        }
    }
    @Published var shelfStyle: ShelfStyle {
        didSet {
            guard oldValue != shelfStyle else { return }
            defaults.set(shelfStyle.rawValue, forKey: "shelfStyle")
            onShelfContentChanged?()
        }
    }
    @Published var shelfPlacement: ShelfPlacement {
        didSet {
            guard oldValue != shelfPlacement else { return }
            defaults.set(shelfPlacement.rawValue, forKey: "shelfPlacement")
            onShelfContentChanged?()
        }
    }
    @Published var shelfAlignment: ShelfAlignment {
        didSet {
            guard oldValue != shelfAlignment else { return }
            defaults.set(shelfAlignment.rawValue, forKey: "shelfAlignment")
            onShelfContentChanged?()
        }
    }
    @Published var shelfLiveIcons: Bool {
        didSet {
            guard oldValue != shelfLiveIcons else { return }
            defaults.set(shelfLiveIcons, forKey: "shelfLiveIcons")
            onShelfLiveIconsChanged?()
            updateLiveReveal()
        }
    }
    @Published private(set) var liveRevealBundles: Set<String>
    private var activeLiveReveals: Set<String> = []
    private var liveSessionAuthorized = false

    func setLiveSessionAuthorized(_ value: Bool) {
        liveSessionAuthorized = value
        updateLiveReveal()
    }

    func setLiveReveal(_ enabled: Bool, for item: MenuItem) {
        if enabled {
            guard policy.category(item.bundle) == .automatic, shelfLiveEligible(item),
                  collected.contains(where: { $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element) }) else { return }
            liveRevealBundles.insert(item.bundle)
            if !shelfLiveIcons { shelfLiveIcons = true }
        } else {
            liveRevealBundles.remove(item.bundle)
        }
        defaults.set(liveRevealBundles.sorted(), forKey: "liveRevealBundles")
        updateLiveReveal()
    }

    // A passive poll never expands overflow. Only explicit per-app consent
    // lets that app share the menu bar while the shelf is actually visible.
    var liveRevealTargets: Set<String> {
        guard liveSessionAuthorized, hideRequested, shelfLiveIcons, !shelfLivePermissionDenied,
              shelfVisible?() == true, !liveRevealBundles.isEmpty else { return [] }
        return Set(collected.compactMap { item in
            liveRevealBundles.contains(item.bundle) && shelfLiveEligible(item) ? item.bundle : nil
        })
    }

    func updateLiveReveal() {
        guard activeLiveReveals != liveRevealTargets else { return }
        applyHiding()
    }

    @Published var menuRehideDelay: MenuRehideDelay {
        didSet { defaults.set(menuRehideDelay.rawValue, forKey: "menuRehideDelay") }
    }
    @Published private var appearancePreferences: ShelfAppearancePreferences
    var shelfAppearance: ShelfAppearance { appearancePreferences.appearance }
    var shelfPresets: [ShelfAppearancePreset] { appearancePreferences.presets }
    var selectedShelfPresetID: String { appearancePreferences.selectedID }
    var onShelfAppearanceChanged: (() -> Void)?

    private var pendingAppearanceSave: DispatchWorkItem?

    private func changeAppearance(continuous: Bool = false, _ edit: (inout ShelfAppearancePreferences) -> Void) {
        var updated = appearancePreferences
        edit(&updated)
        guard updated != appearancePreferences else { return }
        let needsRedraw = updated.appearance != shelfAppearance
        appearancePreferences = updated
        // Preview immediately, serialize once at the end of a continuous edit.
        pendingAppearanceSave?.cancel()
        let save = DispatchWorkItem { [weak self] in self?.flushAppearanceChanges() }
        pendingAppearanceSave = save
        if continuous { DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: save) }
        else { flushAppearanceChanges() }
        if needsRedraw { onShelfAppearanceChanged?() }
    }
    func flushAppearanceChanges() {
        guard let pendingAppearanceSave else { return }
        pendingAppearanceSave.cancel()
        self.pendingAppearanceSave = nil
        if let data = try? JSONEncoder().encode(appearancePreferences) {
            defaults.set(data, forKey: "shelfAppearancePreferences")
        }
    }
    func selectShelfPreset(_ id: String) { changeAppearance { $0.select(id) } }
    func setShelfAppearance(_ appearance: ShelfAppearance, continuous: Bool = false) {
        changeAppearance(continuous: continuous) { $0.customize(appearance) }
    }
    func saveShelfPreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !shelfPresets.flatMap(\.reservedNames).contains(where: { $0.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) else { return }
        changeAppearance { _ = $0.save(named: trimmed) }
    }
    func updateShelfPreset(_ id: String) { changeAppearance { $0.update(id) } }
    func deleteShelfPreset(_ id: String) { changeAppearance { $0.delete(id) } }

    private let defaults: UserDefaults
    private let isAccessibilityTrusted: () -> Bool
    private let scanMenuItems: (@escaping (MenuSnapshot) -> Void) -> Void
    let discovery: MenuDiscovery
    let hiding: HidingService
    let iconLibrary: IconLibrary
    let shelfEditor = ShelfEditorState()
    @Published var settingsPane: SettingsPane {
        didSet {
            if oldValue != settingsPane { defaults.set(settingsPane.rawValue, forKey: "settingsPane") }
        }
    }
    @Published var iconSettingsBundle: String?
    private var applicationRefreshTask: Task<Void, Never>?
    private var systemRefreshTask: Task<Void, Never>?
    private var systemTransition = MenuBarSystemTransition()
    private static var unsettledMenuBarMessage: String { L("model.theMenuBarIsStillStarting") }
    private var refreshGeneration = 0
    private var refreshWatchdog: Task<Void, Never>?
    private var refreshWaiters: [() -> Void] = []
    // Keep one trailing scan for changes that arrived after enumeration began.
    private var scanAgain = false
    private var rescanIcons = false
    private var scanFailure: String?
    private var openingBundle: String?
    private let nativeReveal = NativeReveal()
    private var captureID: UUID?
    @Published private(set) var writingLayout = false
    private var interactionGeneration = 0
    private var menuObserver: AXObserver?
    private var observedElement: AXUIElement?
    private var menuContext: MenuContext?
    var preferredDisplay: CGRect?
    var showSettings: (() -> Void)?
    var closeShelf: (() -> Void)?
    var onRecovery: (() -> Void)?
    var shelfVisible: (() -> Bool)?
    var onShelfContentChanged: (() -> Void)?
    var onShelfLiveIconsChanged: (() -> Void)?
    var onShelfMenuClosed: ((MenuItem, @escaping () -> Bool) -> Void)?
    private var iconUpdateQueued = false
    private(set) var groups: [(bundle: String, items: [MenuItem])] = []
    private var cachedCollection: [MenuItem]?
    private var appIcons: [String: (pid: pid_t, image: NSImage)] = [:]
    let layoutURL: URL
    let layoutService: MenuBarLayoutService
    @Published private(set) var shelfOrder: ShelfOrder { didSet { cachedCollection = nil } }
    @Published private(set) var layoutNotice: String?
    @Published private(set) var nativeLayout: MenuBarLayout? { didSet { cachedCollection = nil } }
    private(set) var customOrder: [String] { didSet { cachedCollection = nil } }
    @Published private(set) var savedShelfOrder: [String]

    func saveOrderSnapshot(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        savedShelfOrder = ids
        defaults.set(ids, forKey: "shelfOrderSnapshot")
    }

    var collected: [MenuItem] {
        if let cachedCollection { return cachedCollection }
        let ordered = orderedShelfItems(shelfOrder)
        cachedCollection = ordered
        return ordered
    }

    func orderedShelfItems(_ order: ShelfOrder) -> [MenuItem] {
        let ids = order == .custom ? customOrder : (nativeLayout?.orderedBundles ?? [])
        var ranks: [String: Int] = [:]
        if order != .name {
            for (rank, id) in ids.enumerated() { ranks[id] = rank }
        }
        func rank(_ item: MenuItem) -> Int {
            if order == .system && !singleItemBundles.contains(item.bundle) { return .max }
            return ranks[order == .system ? item.bundle : item.id] ?? .max
        }
        return items.filter { policy.category($0.bundle) == .automatic }
            .sorted { a, b in
                if rank(a) != rank(b) { return rank(a) < rank(b) }
                return ShelfOrderKey(name: a.name, id: a.id) < ShelfOrderKey(name: b.name, id: b.id)
            }
    }

    func setShelfOrder(_ order: ShelfOrder, ids: [String] = []) {
        if order == .custom && !ids.isEmpty {
            var seen = Set<String>()
            customOrder = (ids + customOrder).filter { seen.insert($0).inserted }
            defaults.set(customOrder, forKey: "shelfCustomOrder")
        }
        if order == .system { readLayout() }
        shelfOrder = order
        defaults.set(order.rawValue, forKey: "shelfOrder")
        onShelfContentChanged?()
    }

    func readLayout() {
        do {
            let layout = try MenuBarLayout.read(layoutURL)
            if nativeLayout != layout { nativeLayout = layout }
            if layoutNotice != nil { layoutNotice = nil }
        } catch {
            nativeLayout = nil
            layoutNotice = error.localizedDescription
        }
    }

    var layoutChangesAllowed: Bool {
        !hiding.suspended && phase != .activating && menuContext == nil && captureID == nil && !writingLayout
    }

    func updateSystemLayout(_ bundles: [String]?, expected: MenuBarLayout) async throws {
        guard layoutChangesAllowed else { throw NativeReadError.busy }
        writingLayout = true
        defer { writingLayout = false }
        if let bundles {
            _ = try await layoutService.apply(bundles, expected: expected)
        } else {
            _ = try await layoutService.restore()
        }
    }

    var apiAvailable: Bool { hiding.available }
    var ownBundle: String { Bundle.main.bundleIdentifier ?? "local.qiushan.MBAR" }
    func toggleShelfLock() { shelfLock.toggle() }
    func unlockShelf() { if shelfLock.isLocked { shelfLock.unlock() } }
    func setShowsShelfLock(_ value: Bool) {
        shelfLock.setShowsButton(value)
        defaults.set(value, forKey: "showShelfLockButton")
        onShelfContentChanged?()
    }
    init(hiding: HidingService? = nil, iconLibrary: IconLibrary? = nil, defaults: UserDefaults = .standard,
         isAccessibilityTrusted: @escaping () -> Bool = AXIsProcessTrusted,
         scanMenuItems: ((@escaping (MenuSnapshot) -> Void) -> Void)? = nil,
         layoutURL: URL = MenuBarLayout.url) {
        self.defaults = defaults
        language = AppLanguage.preference(in: defaults)
        self.isAccessibilityTrusted = isAccessibilityTrusted
        let discovery = MenuDiscovery()
        self.discovery = discovery
        self.scanMenuItems = scanMenuItems ?? { discovery.scan(includeGeometry: false, completion: $0) }
        let initiallyTrusted = isAccessibilityTrusted()
        trusted = initiallyTrusted
        settingsPane = initiallyTrusted ? defaults.string(forKey: "settingsPane").flatMap(SettingsPane.init(rawValue:)) ?? .apps : .apps
        appearancePreferences = defaults.data(forKey: "shelfAppearancePreferences").flatMap {
            try? JSONDecoder().decode(ShelfAppearancePreferences.self, from: $0)
        } ?? ShelfAppearancePreferences()
        storedIconScale = ShelfIconScale.normalized((defaults.object(forKey: "shelfIconScale") as? NSNumber)?.doubleValue ?? 1)
        itemStyles = defaults.data(forKey: "shelfItemStyles").flatMap {
            try? JSONDecoder().decode([String: ShelfItemStyle].self, from: $0)
        } ?? [:]
        shelfToolsSide = defaults.string(forKey: "shelfToolsSide").flatMap(ShelfToolsSide.init(rawValue:)) ?? .right
        linkSpacing = defaults.bool(forKey: "linkSpacing")
        shelfSpacing = defaults.string(forKey: "shelfSpacing").flatMap(ShelfSpacing.init(rawValue:)) ?? .standard
        shelfStyle = defaults.string(forKey: "shelfStyle").flatMap(ShelfStyle.init(rawValue:)) ?? .strip
        shelfPlacement = defaults.string(forKey: "shelfPlacement").flatMap(ShelfPlacement.init(rawValue:)) ?? .anchor
        shelfAlignment = defaults.string(forKey: "shelfAlignment").flatMap(ShelfAlignment.init(rawValue:)) ?? .left
        shelfLiveIcons = defaults.bool(forKey: "shelfLiveIcons")
        liveRevealBundles = Set(defaults.stringArray(forKey: "liveRevealBundles") ?? [])
        menuRehideDelay = MenuRehideDelay(rawValue: defaults.double(forKey: "menuRehideDelay")) ?? .brief
        shelfLock = ShelfLockPolicy(showsButton: defaults.object(forKey: "showShelfLockButton") as? Bool ?? true)
        hideRequested = defaults.bool(forKey: "hidingEnabled")
        self.hiding = hiding ?? HidingService()
        let library = iconLibrary ?? IconLibrary()
        self.iconLibrary = library
        menuSpacing = MenuBarSpacingService(record: library.directory.appendingPathComponent("MenuSpacingUndo.plist"))
        self.layoutURL = layoutURL
        layoutService = MenuBarLayoutService(url: layoutURL, backup: library.directory.appendingPathComponent("MenuBarUndo.plist"))
        shelfOrder = defaults.string(forKey: "shelfOrder").flatMap(ShelfOrder.init(rawValue:)) ?? .name
        customOrder = defaults.stringArray(forKey: "shelfCustomOrder") ?? []
        savedShelfOrder = defaults.stringArray(forKey: "shelfOrderSnapshot") ?? []
        let saved = (defaults.dictionary(forKey: "itemCategories") as? [String: String] ?? [:]).compactMapValues(ItemCategory.init(rawValue:))
        let legacy = Set(defaults.stringArray(forKey: "selectedBundles") ?? [])
        policy = ShelfPolicy(assignments: saved, legacySelected: legacy)
        defaults.set(policy.assignments.mapValues(\.rawValue), forKey: "itemCategories")
        for (key, data) in defaults.dictionary(forKey: "shelfIconRecipes") ?? [:] {
            guard let raw = data as? Data,
                  let value = try? IconRecipe.parse(String(decoding: raw, as: UTF8.self), bundle: key) else { continue }
            iconRecipes[key] = value
        }
        if shelfOrder == .system { readLayout() }
        self.iconLibrary.onChange = { [weak self] in self?.queueIconUpdate() }
        self.hiding.onChange = { [weak self] phase, message in
            guard let self else { return }
            if self.phase != phase { self.phase = phase }
            if let message {
                self.error = message
                if phase == .visible { self.hideRequested = false; self.defaults.set(false, forKey: "hidingEnabled") }
            }
        }
    }
    func setCategory(_ bundle: String, _ category: ItemCategory) {
        guard MenuPolicy.canHide(bundle, own: ownBundle), policy.category(bundle) != category else { return }
        cancelNativeRead()
        policy.assignments[bundle] = category
        if category != .automatic, liveRevealBundles.remove(bundle) != nil {
            defaults.set(liveRevealBundles.sorted(), forKey: "liveRevealBundles")
        }
        defaults.set(policy.assignments.mapValues(\.rawValue), forKey: "itemCategories")
        let retained = Set(collected.map(\.id))
        if !retained.isSuperset(of: previews.keys) { previews = previews.filter { retained.contains($0.key) } }
        applyHiding()
        if shelfVisible?() == true {
            iconLibrary.reconcile(items, priority: policy.automatic)
            publishIconPreviews()
        } else {
            onShelfContentChanged?()
        }
    }
    func checkPermissions() {
        let previouslyTrusted = trusted
        let current = isAccessibilityTrusted()
        if current != trusted { trusted = current }
        if trusted && !previouslyTrusted { error = nil }
        if !trusted {
            if previouslyTrusted || hideRequested || refreshing || !items.isEmpty {
                invalidateRefresh()
                restoreAll()
                items = []
                iconLibrary.reconcile([], priority: [])
                finishRefreshWaiters()
            }
            let message = L("model.allowAccessibilityToFindAndOpen")
            if error != message { error = message }
        }
    }
    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        PermissionAssistant.shared.show(.accessibility, model: self)
    }
    func repairAccessibility() {
        PermissionAssistant.shared.repair(model: self)
    }
    func recheckOnActivation() {
        let wasTrusted = trusted
        checkPermissions()
        if !wasTrusted && trusted { refreshContents() }
    }
    private func finishRefreshWaiters() {
        let callbacks = refreshWaiters; refreshWaiters.removeAll()
        for callback in callbacks { callback() }
    }
    private func invalidateRefresh() {
        refreshWatchdog?.cancel()
        refreshWatchdog = nil
        refreshGeneration += 1
        scanAgain = false
        rescanIcons = false
        if refreshing { refreshing = false }
    }
    func refreshContents() {
        if shelfOrder == .system { readLayout() }
        if hiding.suspended { suspendForSystemChange() }
        refresh(forceIcons: true)
    }
    func refresh(forceIcons: Bool = false, applicationChanged: Bool = false, after: (() -> Void)? = nil) {
        if let after { refreshWaiters.append(after) }
        guard !systemTransition.sleeping else { finishRefreshWaiters(); return }
        checkPermissions()
        guard trusted else { finishRefreshWaiters(); return }
        if refreshing {
            if forceIcons || applicationChanged { scanAgain = true }
            if forceIcons { rescanIcons = true }
            return
        }
        refreshGeneration += 1; let generation = refreshGeneration
        refreshing = true
        refreshWatchdog = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            guard let self, self.refreshGeneration == generation, self.refreshing else { return }
            self.invalidateRefresh()
            self.restoreAll()
            self.scanFailure = L("model.readingTheMenuBarTimedOut")
            self.error = self.scanFailure
            self.finishRefreshWaiters()
        }
        scanMenuItems { [weak self] snapshot in
            guard let self, self.refreshGeneration == generation, self.refreshing else { return }
            self.refreshWatchdog?.cancel()
            self.refreshWatchdog = nil
            self.refreshing = false
            if self.scanAgain {
                let force = self.rescanIcons || forceIcons
                self.scanAgain = false
                self.rescanIcons = false
                // No waiter should resume against a superseded snapshot.
                self.refresh(forceIcons: force)
                return
            }
            let current = snapshot.retainingHosted(self.items) { item in
                guard self.hideRequested, self.policy.hidden.contains(item.bundle),
                      let process = NSRunningApplication(processIdentifier: item.pid) else { return false }
                return !process.isTerminated && process.bundleIdentifier == item.bundle
            }
            let changed = snapshot.error == nil && self.items != current
            if let error = snapshot.error {
                self.scanFailure = error
                self.error = error
            } else {
                if let previous = self.scanFailure, self.error == previous { self.error = nil }
                self.scanFailure = nil
                if changed {
                    self.items = current
                    let valid = Set(current.map(\.id))
                    if !valid.isSuperset(of: self.previews.keys) {
                        self.previews = self.previews.filter { valid.contains($0.key) }
                    }
                }
                self.iconLibrary.reconcile(self.items, priority: self.policy.automatic, force: forceIcons)
                self.updateLiveReveal()
                self.status = self.items.isEmpty ? L("model.noAccessibleMenuBarIconsFound") : L("model.appsFound0", self.groups.count)
            }
            if snapshot.error == nil, self.shelfVisible?() == true {
                self.publishIconPreviews(forceLayout: changed)
            } else if changed {
                self.onShelfContentChanged?()
            }
            self.finishRefreshWaiters()
        }
    }
    func enableHiding(_ enabled: Bool) {
        error = nil
        guard enabled else { restoreAll(); return }
        checkPermissions()
        guard trusted, !policy.hidden.isEmpty else { error = L("model.allowAccessibilityAndChooseAtLeast"); return }
        hideRequested = true
        defaults.set(true, forKey: "hidingEnabled")
        if hiding.suspended { suspendForSystemChange(); return }
        applyHiding()
    }
    func applyHiding(revealing: Set<String> = []) {
        guard !hiding.suspended else { return }
        guard hideRequested, isAccessibilityTrusted() else {
            activeLiveReveals.removeAll()
            hiding.restore()
            return
        }
        let apps = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated && $0.processIdentifier > 0 }
        guard let host = apps.first(where: { $0.bundleIdentifier == "com.apple.MenuBarAgent" }) else {
            suspendForSystemChange()
            return
        }
        let running = Set(apps.compactMap(\.bundleIdentifier))
        activeLiveReveals = liveRevealTargets
        var hidden = policy.hidden.intersection(running).subtracting(revealing).subtracting(activeLiveReveals)
        // The shelf may close before a click reaches the app. Keep just the
        // clicked item exempt through that handoff and its open menu.
        if let target = openingBundle ?? menuContext?.item.bundle { hidden.remove(target) }
        // An explicit single-icon read is allowed to reveal exactly its target,
        // including an Always Hide item. Its saved category never changes.
        if let target = nativeReveal.bundle { hidden.remove(target) }
        hiding.hide(running: running, selected: hidden, own: ownBundle, hostPID: Int(host.processIdentifier))
    }
    func restoreAll() {
        cancelNativeRead()
        interactionGeneration += 1; stopMenuObserver()
        hideRequested = false
        liveSessionAuthorized = false
        activeLiveReveals.removeAll()
        defaults.set(false, forKey: "hidingEnabled")
        hiding.restore()
        status = L("model.hidingPausedAllIconsAreVisible")
        shelfLock.unlock()
        onRecovery?()
    }
    func shutdown() {
        flushAppearanceChanges()
        invalidateRefresh()
        refreshWaiters.removeAll()
        cancelNativeRead()
        systemRefreshTask?.cancel(); systemTransition.begin(sleeping: true)
        applicationRefreshTask?.cancel(); iconLibrary.shutdown(); interactionGeneration += 1; stopMenuObserver()
        hiding.restore() // Preserve the user's enabled preference across normal restart.
    }
    func prepareForSystemSleep() { reconcileSystemChange(sleeping: true) }
    func resumeFromSystemSleep() { reconcileSystemChange(sleeping: false) }
    func suspendForSystemChange() { reconcileSystemChange() }
    private func reconcileSystemChange(sleeping: Bool? = nil) {
        let token = systemTransition.begin(sleeping: sleeping)
        hiding.suspendForSystemChange()
        cancelNativeRead()
        systemRefreshTask?.cancel()
        interactionGeneration += 1; stopMenuObserver()
        previews.removeAll()
        if systemTransition.sleeping {
            applicationRefreshTask?.cancel()
            // Sleeping AX servers can stall an in-flight scan. Invalidate its
            // callback and watchdog so they cannot pause hiding eight seconds
            // later, after a perfectly normal sleep/wake cycle.
            invalidateRefresh()
            finishRefreshWaiters()
        }
        guard systemTransition.canResume(token) else { return }
        systemRefreshTask = Task { [weak self] in
            // Wake commonly emits several display notifications. Reconcile
            // once after the burst, never against the sleeping host.
            do { try await Task.sleep(nanoseconds: 600_000_000) } catch { return }
            guard let self, !Task.isCancelled, self.systemTransition.canResume(token), self.trusted else { return }
            guard await self.discovery.waitForStableLayout(display: nil),
                  !Task.isCancelled, self.systemTransition.canResume(token) else {
                if !Task.isCancelled, self.systemTransition.canResume(token) {
                    self.error = Self.unsettledMenuBarMessage
                }
                return
            }
            self.refresh { [weak self] in
                guard let self, self.systemTransition.canResume(token) else { return }
                if self.error == Self.unsettledMenuBarMessage { self.error = nil }
                self.hiding.resumeAfterSystemChange()
                self.applyHiding()
            }
        }
    }
    func refreshForApplicationChange() {
        // Invalidate departed processes immediately, before the coalesced AX scan.
        for item in items where NSRunningApplication(processIdentifier: item.pid)?.isTerminated != false {
            iconLibrary.remove(item.bundle)
        }
        if let element = observedElement {
            var pid: pid_t = 0; AXUIElementGetPid(element, &pid)
            if NSRunningApplication(processIdentifier: pid)?.isTerminated != false {
                interactionGeneration += 1; stopMenuObserver()
            }
        }
        applicationRefreshTask?.cancel()
        guard !systemTransition.sleeping else { return }
        applicationRefreshTask = Task { [weak self] in
            // Coalesce launch bursts, then retry delayed status-item creation a bounded number of times.
            for delay in [100_000_000, 400_000_000, 1_000_000_000, 1_500_000_000] as [UInt64] {
                do { try await Task.sleep(nanoseconds: delay) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.refresh(applicationChanged: true) { [weak self] in
                    guard let self else { return }
                    if self.menuObserver == nil { self.applyHiding() }
                }
            }
        }
    }

    func endShelfSession() {
        liveSessionAuthorized = false
        if menuObserver == nil || !activeLiveReveals.isEmpty { applyHiding() }
    }
    func prepareShelf(present: () -> Void) {
        cancelNativeRead()
        interactionGeneration += 1
        stopMenuObserver()
        error = nil
        if shelfOrder == .system { readLayout() }
        // Other applications can delay AX discovery. Present the last known items first.
        publishIconPreviews()
        present()
        refresh()
    }
    // Reconciliation can synchronously change every entry in the library.
    // Read the final state once, while an explicit open still paints immediately.
    private func queueIconUpdate() {
        guard !iconUpdateQueued else { return }
        iconUpdateQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.iconUpdateQueued else { return }
            self.iconUpdateQueued = false
            self.objectWillChange.send()
            self.updateLiveReveal()
            if self.shelfVisible?() == true { self.publishIconPreviews() }
        }
    }
    private func publishIconPreviews(forceLayout: Bool = false) {
        iconUpdateQueued = false
        let shelfItems = collected
        var images: [String: NSImage] = [:], sources: [String: String] = [:], failures: [String: String] = [:]
        for item in shelfItems {
            let entry = iconLibrary.entry(item.bundle)
            if let image = entry.image { images[item.id] = image; sources[item.id] = entry.state.title + L("punctuation.colon") + entry.source }
            else { failures[item.id] = entry.message.isEmpty ? entry.state.title : entry.message }
        }
        let replaced = images.count != previews.count || images.contains(where: { previews[$0.key] !== $0.value })
        if replaced {
            previews = images
        }
        let diagnostics = IconDiagnostics(requested: shelfItems.map(\.id), sources: sources, failures: failures)
        let orderChanged = lastDiagnostics?.requested != diagnostics.requested
        if lastDiagnostics != diagnostics {
            lastDiagnostics = diagnostics
            defaults.set([
                "requested": diagnostics.requested, "loaded": images.keys.sorted(), "sources": sources,
                "failures": failures, "timestamp": Self.diagnosticDate.string(from: Date())
            ], forKey: "lastIconSourceDiagnostics")
        }
        let nextStatus = L("model.iconsReady0", images.count)
        if status != nextStatus { status = nextStatus }
        if forceLayout || replaced || orderChanged { onShelfContentChanged?() }
    }
    func shouldRevealForCapture(_ bundle: String) -> Bool {
        hideRequested && policy.category(bundle) != .visible && !liveRevealTargets.contains(bundle)
    }

    var missingNativeItems: [MenuItem] {
        collected.filter { item in
            iconRecipes[item.bundle] == nil && NativeReveal.canFill(state: iconLibrary.entry(item.bundle).state,
                                 category: policy.category(item.bundle),
                                 single: singleItemBundles.contains(item.bundle) && iconLibrary.canCaptureNative(item.bundle),
                                 hasOverride: iconLibrary.hasOverride(item.bundle))
        }
    }

    func cancelNativeRead() {
        captureID = nil
        nativeReveal.cancel()
    }

    /// Only an explicit, individual read may exempt an Always Hide item.
    /// Batch and passive sampling have separate, narrower visibility rules.
    func readNativePreview(_ bundle: String, intent: NativeReadIntent = .individual,
                           progress: @escaping (NativeReadStage) -> Void = { _ in }) async throws -> NativeIconPreview {
        guard !writingLayout, menuContext == nil, openingBundle == nil, captureID == nil else { throw NativeReadError.busy }
        guard isAccessibilityTrusted(), singleItemBundles.contains(bundle),
              let item = items.first(where: { $0.bundle == bundle }),
              iconLibrary.canCaptureNative(bundle) else { throw NativeReadError.changed }
        let token = UUID()
        captureID = token
        defer { if captureID == token { captureID = nil } }
        func validate() throws {
            try Task.checkCancellation()
            guard captureID == token, !hiding.suspended, isAccessibilityTrusted(), singleItemBundles.contains(bundle),
                  items.contains(where: { $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element) }),
                  intent == .individual || missingNativeItems.contains(where: { $0.id == item.id })
            else { throw NativeReadError.changed }
        }
        progress(.checking)
        // Existing transitions may still be in progress when the user opens Settings.
        let readyBy = ProcessInfo.processInfo.systemUptime + 3
        while hiding.suspended || phase == .activating {
            guard captureID == token, ProcessInfo.processInfo.systemUptime < readyBy else { throw NativeReadError.busy }
            try await Task.sleep(for: .milliseconds(40))
        }
        try validate()
        // Do not leave a private icon exposed behind a system permission prompt.
        try await NativeIconCapture.prepareAccess()
        try validate()
        let reveal = shouldRevealForCapture(bundle)
        func capture() async throws -> NativeIconPreview {
            try validate()
            return try await iconLibrary.nativePreview(bundle) { target in
                guard target.pid == item.pid, CFEqual(target.element, item.element) else { throw NativeReadError.changed }
                return try await NativeIconCapture.requestedSnapshot(target, justRevealed: reveal,
                    allowOverflow: intent == .individual, validate: validate, progress: progress)
            }
        }
        guard reveal else {
            let result = try await capture()
            try validate()
            return result
        }
        let outcome: Result<NativeIconPreview, Error>
        do {
            progress(.revealing)
            let preview = try await nativeReveal.read(bundle: bundle, change: { [weak self] target in
                if target == nil { progress(.restoring) }
                self?.applyHiding()
            }) {
                while self.phase == .activating {
                    try validate()
                    try await Task.sleep(for: .milliseconds(40))
                }
                try validate()
                guard self.hiding.lastRequestSucceeded else { throw NativeReadError.unsettled }
                return try await capture()
            }
            outcome = .success(preview)
        } catch { outcome = .failure(error) }
        // Do not return a successful preview while a replacement assertion is pending.
        while captureID == token && phase == .activating {
            try await Task.sleep(for: .milliseconds(40))
        }
        try validate()
        guard hideRequested else { throw NativeReadError.restore }
        if !liveRevealTargets.contains(bundle) {
            guard hiding.isConfirmedHidden(bundle) else { throw NativeReadError.restore }
            // MenuBarAgent may acknowledge hiding before the icon slides off
            // its last screen. Wait for this target only, not an idle desktop.
            let monitor = MenuDiscovery()
            try await NativeIconCapture.confirmHidden {
                try validate()
                return await monitor.visibleFrames([item]).isEmpty
            }
            try validate()
            guard hiding.isConfirmedHidden(bundle) else { throw NativeReadError.restore }
        }
        return try outcome.get()
    }

    func configureIcon(_ bundle: String) {
        settingsPane = .apps
        showSettings?()
        iconSettingsBundle = bundle
    }
    // Application icons are used only to identify apps in Settings, never in the shelf.
    func settingsIcon(for item: MenuItem) -> NSImage {
        if let cached = appIcons[item.bundle], cached.pid == item.pid { return cached.image }
        let image = NSRunningApplication(processIdentifier: item.pid)?.icon
            ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: item.name)!
        appIcons[item.bundle] = (item.pid, image)
        return image
    }
    func shelfLiveEligible(_ item: MenuItem) -> Bool {
        guard singleItemBundles.contains(item.bundle) else { return false }
        if let recipe = iconRecipes[item.bundle], !recipe.usesSource { return false }
        switch iconLibrary.savedMapping(for: item)?.origin {
        case .custom, .userSelected: return false
        default: return true
        }
    }
    private func liveImage(for item: MenuItem) -> ShelfLiveImage? {
        guard shelfLiveIcons, shelfLiveEligible(item), let sample = liveImages[item.id],
              sample.pid == item.pid, CFEqual(sample.element, item.element) else { return nil }
        return sample
    }
    func shelfImage(for item: MenuItem) -> NSImage? {
        if let sample = liveImage(for: item) { return sample.image }
        if shelfLiveIcons, shelfLiveEligible(item), let glyph = iconLibrary.verifiedStatusGlyph(for: item) { return glyph }
        return previews[item.id]
    }

    /// While the shelf is closed, its last session can predate the user's
    /// latest selection or a resource becoming stale. Prefer the library.
    func appearancePreviewImage(for item: MenuItem) -> NSImage? {
        if let sample = liveImage(for: item) { return sample.image }
        if let entry = iconLibrary.entries[item.bundle] { return entry.image }
        return previews[item.id]
    }
    func shelfItemLabel(for item: MenuItem) -> String {
        // Scan-time status strings can be older than a live glyph or a semantic reading.
        if let value = liveImage(for: item)?.value { return item.name + " · " + value }
        if shelfLiveIcons, item.bundle == ShelfStatusText.bundleID { return item.name }
        return item.title.isEmpty || item.title == item.name ? item.name : item.name + " · " + item.title
    }
    func shelfIconDescription(for item: MenuItem) -> String {
        guard let sample = liveImage(for: item) else { return iconLibrary.entry(item.bundle).state.title }
        return sample.localizedSource
    }
    func replaceLiveImages(_ samples: [String: ShelfLiveImage]) {
        guard !samples.isEmpty || !liveImages.isEmpty else { return }
        let items = collected
        let previousSizes = items.map(shelfGlyphSize)
        liveImages = samples
        if previousSizes != items.map(shelfGlyphSize) { onShelfContentChanged?() }
    }
    private func shelfSourceSize(_ item: MenuItem) -> CGSize? {
        if let recipe = iconRecipes[item.bundle], recipe.off != "source" || recipe.on != "source" {
            return nil
        }
        return shelfImage(for: item)?.size
    }
    func shelfGlyphSize(for item: MenuItem) -> CGSize {
        ShelfMetrics.glyphSize(shelfSourceSize(item), scale: iconScale(for: item))
    }
    var shelfMaxGlyphHeight: CGFloat { collected.map { shelfGlyphSize(for: $0).height }.max() ?? 0 }

    func previewWidth(for item: MenuItem) -> CGFloat {
        ShelfMetrics.itemWidth(shelfSourceSize(item), scale: iconScale(for: item))
    }
    func openItem(_ item: MenuItem, right: Bool, fromSettings: Bool = false) {
        guard fromSettings || policy.category(item.bundle) == .automatic else { return }
        guard !hiding.suspended else { error = L("model.theMenuBarIsRecoveringTry"); return }
        guard !writingLayout else { error = NativeReadError.busy.localizedDescription; return }
        cancelNativeRead()
        openingBundle = item.bundle
        closeShelf?()
        openingBundle = nil
        error = nil
        interactionGeneration += 1; let generation = interactionGeneration
        stopMenuObserver()
        // Only the explicitly clicked app is temporarily exempted. Other
        // always-hidden items never become visible during this menu operation.
        applyHiding(revealing: [item.bundle])
        status = L("model.opening0", item.name)
        let clickedRecipe = fromSettings ? nil : iconRecipes[item.bundle]
        observeMenu(of: item, generation: generation)
        Task { [weak self] in
            guard let self else { return }
            for _ in 0..<80 {
                guard generation == self.interactionGeneration else { return }
                if self.phase != .activating { break }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard generation == self.interactionGeneration else { return }
            self.discovery.press(item, right: right, preferredDisplay: self.preferredDisplay) { [weak self] success, message in
                guard let self, generation == self.interactionGeneration else { return }
                self.recordRecipeClick(item, right: right, success: success, expected: clickedRecipe)
                if let message { self.error = message; self.status = message; self.showSettings?() }
                else { self.status = L("model.theIconWillHideAgainWhen") }
            }
        }
    }
    private final class MenuContext {
        weak var model: AppModel?
        let generation: Int
        let item: MenuItem
        var lifetime = MenuLifetime()
        init(model: AppModel, item: MenuItem, generation: Int) {
            self.model = model
            self.item = item
            self.generation = generation
        }
    }
    private func observeMenu(of item: MenuItem, generation: Int) {
        let root = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(root, 0.2)
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, context in
            guard let context else { return }
            let session = Unmanaged<MenuContext>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async {
                guard let model = session.model, model.menuContext === session, session.generation == model.interactionGeneration else { return }
                if notification as String == kAXMenuOpenedNotification { session.lifetime.opened() }
                else if session.lifetime.closed() { model.menuClosed(session) }
            }
        }
        guard AXObserverCreate(item.pid, callback, &observer) == .success, let observer else { return }
        let context = MenuContext(model: self, item: item, generation: generation)
        let pointer = Unmanaged.passUnretained(context).toOpaque()
        guard AXObserverAddNotification(observer, root, kAXMenuOpenedNotification as CFString, pointer) == .success else { return }
        guard AXObserverAddNotification(observer, root, kAXMenuClosedNotification as CFString, pointer) == .success else {
            AXObserverRemoveNotification(observer, root, kAXMenuOpenedNotification as CFString); return
        }
        menuContext = context; menuObserver = observer; observedElement = root
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
    private func menuClosed(_ session: MenuContext) {
        let closed = session.lifetime
        let stillClosed = { [weak self, weak session] in
            guard let self, let session else { return false }
            return self.menuContext === session && session.generation == self.interactionGeneration && session.lifetime == closed
        }
        onShelfMenuClosed?(session.item, stillClosed)
        DispatchQueue.main.asyncAfter(deadline: .now() + menuRehideDelay.rawValue) { [weak self] in
            guard let self, stillClosed() else { return }
            self.stopMenuObserver()
            if self.hideRequested { self.applyHiding() }
        }
    }
    private func stopMenuObserver() {
        if let observer = menuObserver {
            if let element = observedElement {
                AXObserverRemoveNotification(observer, element, kAXMenuOpenedNotification as CFString)
                AXObserverRemoveNotification(observer, element, kAXMenuClosedNotification as CFString)
            }
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        menuObserver = nil; observedElement = nil; menuContext = nil
    }
}
