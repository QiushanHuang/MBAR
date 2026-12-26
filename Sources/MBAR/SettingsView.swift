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
            Button("退出 MBAR") { NSApp.terminate(nil) }
            Spacer()
            if !model.trusted, model.settingsPane != .apps {
                Button("打开辅助功能设置", action: model.requestAccessibility)
            }
            let locked = model.shelfLock.isLocked && model.shelfVisible?() == true
            Button {
                if locked { model.unlockShelf() }
                (NSApp.delegate as? AppDelegate)?.toggleShelf()
            } label: {
                Label(locked ? "解锁并收起" : "打开下拉栏", systemImage: locked ? "lock.open" : "chevron.down")
            }
            .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
            .disabled(!model.trusted)
            .help(model.trusted ? (locked ? "解锁并收起当前下拉栏" : "打开 MBAR 下拉栏") : "请先允许辅助功能")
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

    private var hidingUnavailable: String? {
        if !model.trusted { return "请先允许辅助功能。" }
        if !model.apiAvailable { return "当前系统无法启用隐藏。" }
        if model.policy.hidden.isEmpty { return "先将应用收入下拉栏或设为始终隐藏。" }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.trusted { toolbar }
            appList
            hidingControls
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Button { searching = true } label: {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).keyboardShortcut("f")
                .accessibilityLabel("搜索应用").help("搜索应用  ⌘F")
                TextField("搜索应用", text: $filter.query)
                    .textFieldStyle(.plain).focused($searching)
                    .onExitCommand { filter.query = ""; searching = false }
                if !filter.query.isEmpty {
                    Button { filter.query = ""; searching = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel("清空搜索")
                }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(searching ? Color.accentColor : .clear, lineWidth: 2))
            Picker("筛选显示方式", selection: $filter.category) {
                Text("全部应用 · \(model.groups.count)").tag(Optional<ItemCategory>.none)
                ForEach(ItemCategory.allCases, id: \.self) { category in
                    let count = model.groups.filter { model.policy.category($0.bundle) == category }.count
                    Text("\(category.title) · \(count)").tag(Optional(category))
                }
            }
            .labelsHidden().frame(width: 152)
            if !model.missingNativeItems.isEmpty {
                Button("补全图标…") { showsFill = true }
                    .help("选择需要临时显示并读取图标的应用")
            }
            Button { model.refreshContents() } label: {
                ZStack {
                    Image(systemName: "arrow.clockwise").opacity(model.refreshing ? 0 : 1)
                    if model.refreshing { ProgressView().controlSize(.small) }
                }.frame(width: 16, height: 16)
            }
            .keyboardShortcut("r").disabled(model.refreshing)
            .help("刷新菜单栏应用  ⌘R").accessibilityLabel(model.refreshing ? "正在刷新" : "刷新菜单栏应用")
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
                    Text("没有匹配的应用").font(.headline)
                    Button("清除筛选") { filter = AppListFilter() }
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
            HStack(spacing: 5) {
                Toggle("启用隐藏", isOn: Binding(get: { model.hideRequested }, set: { model.enableHiding($0) }))
                    .toggleStyle(.switch).controlSize(.small)
                    .disabled(!model.hideRequested && hidingUnavailable != nil)
                    .help(model.hideRequested ? "关闭后显示全部图标并暂停隐藏。" : (hidingUnavailable ?? "按应用的显示方式隐藏菜单栏图标。"))
                InfoButton(label: "显示方式与恢复说明",
                           detail: "收纳的应用可从下拉栏打开。始终隐藏的应用只能从这里临时打开。隐藏使用系统私有接口，可能影响系统菜单项或通知中心。遇到异常时，请点“显示全部（暂停）”。")
                Spacer()
                if model.hideRequested {
                    Button("显示全部（暂停）", action: model.restoreAll)
                        .help("恢复所有菜单栏图标，并暂停隐藏，保留每个应用的选择")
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
                Text("正在读取菜单栏…").foregroundStyle(.secondary)
            } else if !model.trusted {
                Image(systemName: "hand.raised").font(.largeTitle).foregroundStyle(Color.mbarAccent)
                Text("允许辅助功能后管理菜单栏应用").font(.headline)
                Button("打开辅助功能设置", action: model.requestAccessibility)
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                HStack(spacing: 14) {
                    Button("重新检查", action: model.refreshContents)
                    if PermissionTarget.current != nil {
                        Button("重新授权辅助功能…", action: model.repairAccessibility)
                            .help("更新后仍显示旧授权？确认后只重置 MBAR 的辅助功能记录。")
                    }
                }
            } else {
                Image(systemName: "menubar.rectangle").font(.title2).foregroundStyle(.secondary)
                Text("没有可读取的菜单栏应用").foregroundStyle(.secondary)
                Button("刷新", action: model.refreshContents)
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
                    Text("\(count) 个图标").font(.caption).foregroundStyle(.secondary)
                        .help("此应用的菜单栏图标一起设置。")
                }
            }
            Spacer(minLength: 4)
            if category != .visible {
                Button { model.openItem(item, right: false, fromSettings: true) } label: {
                    Image(systemName: "arrow.up.forward.square").frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help("临时打开 \(item.name) 的菜单").accessibilityLabel("临时打开 \(item.name) 的菜单")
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
                    Text(needsIcon ? "选择图标…" : "图标…")
                }.frame(minWidth: 56)
            }
            .help(entry.state.rawValue + (model.itemStyle(item.bundle).isInherited ? " · 图标来源与外观" : " · 已单独设置外观"))
            .accessibilityLabel("\(item.name) 图标设置，\(entry.state.rawValue)")
            Picker("\(item.name) 的显示方式", selection: Binding(get: { model.policy.category(item.bundle) }, set: { model.setCategory(item.bundle, $0) })) {
                ForEach(ItemCategory.allCases, id: \.self) { category in Text(category.title).tag(category) }
            }
            .labelsHidden().pickerStyle(.menu).frame(width: 132)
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
