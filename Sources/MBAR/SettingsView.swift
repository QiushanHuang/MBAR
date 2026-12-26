import AppKit
import MBARCore
import SwiftUI

extension Color {
    // System teal is very bright on a light window with a white action label.
    // Keep the original teal identity while preserving contrast in both modes.
    static let mbarAccent = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return dark ? NSColor(srgbRed: 0.19, green: 0.83, blue: 0.77, alpha: 1)
                    : NSColor(srgbRed: 0.015, green: 0.42, blue: 0.44, alpha: 1)
    })
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var showsLayout = false
    @State private var showsFill = false
    @State private var filter = AppListFilter()

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch model.settingsPane {
                case .apps:
                    AppListSettings(model: model, filter: $filter, showsFill: $showsFill)
                case .shelf:
                    ShelfLayoutSettings(model: model, showsLayout: $showsLayout)
                case .appearance:
                    ShelfAppearanceSettings(model: model)
                }
            }
            .id(model.language)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if model.trusted, let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22).padding(.bottom, 10)
            }
            Divider()
            footer
        }
        .frame(minWidth: 580, minHeight: 452)
        .environment(\.locale, AppLanguage.locale)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showsFill) { NativeFillView(model: model) }
        .sheet(isPresented: $showsLayout) { MenuBarLayoutEditor(model: model) }
        .sheet(isPresented: Binding(get: { model.iconSettingsBundle != nil }, set: { if !$0 { model.iconSettingsBundle = nil } })) {
            if let bundle = model.iconSettingsBundle {
                IconSettingsView(library: model.iconLibrary, bundle: bundle,
                    name: model.items.first(where: { $0.bundle == bundle })?.name ?? bundle,
                    dismiss: { model.iconSettingsBundle = nil },
                    readWithReveal: model.shouldRevealForCapture(bundle)
                        ? { try await model.readNativePreview(bundle) } : nil,
                    shelfAppearance: model.shelfAppearance, globalScale: model.shelfIconScale, workshopModel: model,
                    itemStyle: Binding(get: { model.itemStyle(bundle) }, set: { model.setItemStyle($0, for: bundle) }))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(L("menu.quitMBAR")) { NSApp.terminate(nil) }
            Menu {
                Picker(L("language.title"), selection: Binding(get: { model.language }, set: model.selectLanguage)) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.inline)
            } label: {
                Label(L("language.title"), systemImage: "globe")
            }
            .fixedSize()
            .accessibilityLabel(L("language.choose"))
            .help(L("language.help"))
            Spacer()
            if !model.trusted, model.settingsPane != .apps {
                Button(L("apps.openAccessibilitySettings"), action: model.requestAccessibility)
            }
            let locked = model.shelfLock.isLocked && model.shelfVisible?() == true
            Button {
                if locked { model.unlockShelf() }
                (NSApp.delegate as? AppDelegate)?.toggleShelf()
            } label: {
                Label(locked ? L("apps.unlockClose") : L("menu.openShelf"), systemImage: locked ? "lock.open" : "chevron.down")
            }
            .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
            .disabled(!model.trusted)
            .help(model.trusted ? (locked ? L("apps.unlockAndCloseTheCurrentShelf") : L("apps.openTheMBARShelf")) : L("apps.allowAccessibilityFirst"))
        }
        .padding(.horizontal, 22).padding(.vertical, 13)
    }
}

struct AppListFilter: Equatable {
    var query = ""
    var category: ItemCategory?
    var hasFilter: Bool { category != nil || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func matches(_ item: MenuItem, policy: ShelfPolicy) -> Bool {
        if let category, policy.category(item.bundle) != category { return false }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || item.name.localizedStandardContains(text) || item.bundle.localizedStandardContains(text)
    }
}

private struct AppListSettings: View {
    @ObservedObject var model: AppModel
    @Binding var filter: AppListFilter
    @Binding var showsFill: Bool
    @FocusState private var searching: Bool
    @State private var requestedLiveItem: MenuItem?
    private var scanning: Bool {
        model.refreshing || model.iconLibrary.entries.values.contains(where: \.scanning)
    }

    private var hidingUnavailable: String? {
        if !model.trusted { return L("apps.allowAccessibilityFirstDetail") }
        if !model.apiAvailable { return L("apps.hidingIsUnavailableOnThisSystem") }
        if model.policy.hidden.isEmpty { return L("apps.moveAnAppToTheShelf") }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.trusted { toolbar }
            appList
            hidingControls
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .alert(L("scan.confirmLive", requestedLiveItem?.name ?? ""),
               isPresented: Binding(get: { requestedLiveItem != nil }, set: { if !$0 { requestedLiveItem = nil } }),
               presenting: requestedLiveItem) { item in
            Button(L("scan.enableLive")) { model.setLiveReveal(true, for: item) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(L("scan.aboutLive"))
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Button { searching = true } label: {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).keyboardShortcut("f")
                .accessibilityLabel(L("apps.searchApps")).help(L("apps.searchAppsF"))
                TextField(L("apps.searchApps"), text: $filter.query)
                    .textFieldStyle(.plain).focused($searching)
                    .onExitCommand { filter.query = ""; searching = false }
                if !filter.query.isEmpty {
                    Button { filter.query = ""; searching = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel(L("apps.clearSearch"))
                }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(searching ? Color.accentColor : .clear, lineWidth: 2))
            Picker(L("apps.visibilityFilter"), selection: $filter.category) {
                Text(L("apps.allApps0", model.groups.count)).tag(Optional<ItemCategory>.none)
                ForEach(ItemCategory.allCases, id: \.self) { category in
                    let count = model.groups.filter { model.policy.category($0.bundle) == category }.count
                    Text("\(category.title) · \(count)").tag(Optional(category))
                }
            }
            .labelsHidden().frame(width: AppLanguage.current == .english ? 190 : 152)
            if !model.missingNativeItems.isEmpty {
                Button(L("apps.fillIcons")) { showsFill = true }
                    .help(L("apps.chooseMissingIconsToRevealAnd"))
            }
            Button { model.refreshContents() } label: {
                ZStack {
                    Image(systemName: "arrow.clockwise").opacity(scanning ? 0 : 1)
                    if scanning { ProgressView().controlSize(.small) }
                }.frame(width: 16, height: 16)
            }
            .keyboardShortcut("r")
            .help(L("scan.refreshHint")).accessibilityLabel(scanning ? L("apps.refreshing") : L("apps.refreshMenuBarApps"))
        }
    }

    private var appList: some View {
        let groups = model.groups.filter { group in
            group.items.first.map { filter.matches($0, policy: model.policy) } ?? false
        }
        return Group {
            if model.groups.isEmpty {
                emptyState
            } else if groups.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").font(.title).foregroundStyle(.secondary)
                    Text(L("apps.noMatchingApps")).font(.headline)
                    Button(L("apps.clearFilters")) { filter = AppListFilter() }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(groups, id: \.bundle) { group in
                            if let item = group.items.first {
                                appRow(item, count: group.items.count)
                                if group.bundle != groups.last?.bundle { Divider().padding(.leading, 54) }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .settingsGroup()
    }

    private var hidingControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.shelfLiveIcons && model.shelfLivePermissionDenied {
                HStack {
                    Label(L("scan.accessNeeded"), systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("batch.screenRecordingSettings")) { ScreenCaptureAccess.shared.openSettings() }
                        .controlSize(.small)
                }
            }
            HStack(spacing: 5) {
                Toggle(L("apps.enableHiding"), isOn: Binding(get: { model.hideRequested }, set: { model.enableHiding($0) }))
                    .toggleStyle(.switch).controlSize(.small)
                    .disabled(!model.hideRequested && hidingUnavailable != nil)
                    .help(model.hideRequested ? L("apps.turnOffToShowAllIcons") : (hidingUnavailable ?? L("apps.hideMenuBarIconsAccordingTo")))
                InfoButton(label: L("apps.aboutVisibilityAndRecovery"),
                           detail: L("apps.openCollectedAppsFromTheShelf"))
                Spacer()
                if model.hideRequested {
                    Button(L("apps.showAllPause"), action: model.restoreAll)
                        .help(L("apps.showAllMenuBarIconsAnd"))
                } else if model.trusted, let reason = hidingUnavailable {
                    Text(reason).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            if model.refreshing {
                ProgressView()
                Text(L("apps.readingTheMenuBar")).foregroundStyle(.secondary)
            } else if !model.trusted {
                Image(systemName: "hand.raised").font(.largeTitle).foregroundStyle(Color.mbarAccent)
                Text(L("apps.allowAccessibilityToManageMenuBar")).font(.headline)
                Button(L("apps.openAccessibilitySettings"), action: model.requestAccessibility)
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                HStack(spacing: 14) {
                    Button(L("apps.checkAgain"), action: model.refreshContents)
                    if PermissionTarget.current != nil {
                        Button(L("menu.reauthorizeAccessibility"), action: model.repairAccessibility)
                            .help(L("apps.accessBrokenAfterUpdatingConfirmTo"))
                    }
                }
            } else {
                Image(systemName: "menubar.rectangle").font(.title2).foregroundStyle(.secondary)
                Text(L("apps.noAccessibleMenuBarApps")).foregroundStyle(.secondary)
                Button(L("apps.refresh"), action: model.refreshContents)
            }
        }.padding(10)
    }

    private func appRow(_ item: MenuItem, count: Int) -> some View {
        let category = model.policy.category(item.bundle)
        let entry = model.iconLibrary.entry(item.bundle)
        let hasRecipe = model.iconRecipes[item.bundle] != nil
        let needsIcon = !hasRecipe && [.needsSelection, .missing, .stale, .failed].contains(entry.state) && category == .automatic
        return HStack(spacing: 10) {
            Image(nsImage: model.settingsIcon(for: item)).resizable().scaledToFit().frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle).help(item.name)
                if count > 1 {
                    Text(L("apps.icons", count)).font(.caption).foregroundStyle(.secondary)
                        .help(L("apps.thisSettingAppliesToAllMenu"))
                } else if category == .automatic {
                    let selected = model.liveRevealBundles.contains(item.bundle)
                    let eligible = model.shelfLiveEligible(item)
                    if selected || eligible {
                        Toggle(L("scan.liveOnOpen"), isOn: Binding(get: { selected }, set: { value in
                            if value { requestedLiveItem = item }
                            else { model.setLiveReveal(false, for: item) }
                        }))
                        .toggleStyle(.checkbox).controlSize(.mini).font(.caption)
                        .foregroundStyle(.secondary).lineLimit(1)
                        .accessibilityLabel(L("scan.liveLabel", item.name))
                        .help(!eligible ? L("scan.manualPriority") : L("scan.liveHint"))
                    }
                }
            }
            Spacer(minLength: 4)
            if category != .visible {
                Button { model.openItem(item, right: false, fromSettings: true) } label: {
                    Image(systemName: "arrow.up.forward.square").frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help(L("apps.openTheMenuFor0Temporarily", item.name)).accessibilityLabel(L("apps.openTheMenuFor0Temporarily", item.name))
            }
            Button { model.iconSettingsBundle = item.bundle } label: {
                HStack(spacing: 5) {
                    if hasRecipe {
                        Image(systemName: "wand.and.stars").foregroundStyle(Color.mbarAccent)
                    } else if !model.itemStyle(item.bundle).isInherited {
                        Image(systemName: "paintpalette.fill").foregroundStyle(Color.mbarAccent)
                    } else if let image = entry.image {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 17, height: 16)
                    } else if needsIcon {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                    }
                    Text(needsIcon ? L("apps.chooseIcon") : L("apps.icon"))
                }.frame(minWidth: 56)
            }
            .help(entry.state.title + (model.itemStyle(item.bundle).isInherited ? L("apps.iconSourceAndAppearance") : L("apps.customAppearance")))
            .accessibilityLabel(L("apps.0IconSettings1", item.name, entry.state.title))
            Picker(L("apps.visibilityFor0", item.name), selection: Binding(get: { model.policy.category(item.bundle) }, set: { model.setCategory(item.bundle, $0) })) {
                ForEach(ItemCategory.allCases, id: \.self) { category in Text(category.title).tag(category) }
            }
            .labelsHidden().pickerStyle(.menu).frame(width: AppLanguage.current == .english ? 166 : 132)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}

extension View {
    func settingsGroup() -> some View {
        background(Color(nsColor: .controlBackgroundColor).opacity(0.62), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08), lineWidth: 1))
    }
}
