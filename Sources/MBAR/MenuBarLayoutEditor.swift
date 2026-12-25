import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MenuBarLayoutEditor: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var system = false
    @State private var order: ShelfOrder = .name
    @State private var shelfIDs: [String] = []
    @State private var systemIDs: [String] = []
    @State private var baseline: MenuBarLayout?
    @State private var originalIDs: [String] = []
    @State private var message: String?
    @State private var shelfNotice: String?
    @State private var working = false
    @State private var confirm: Action?
    @State private var canRestore = false

    private enum Action: String, Identifiable {
        case apply = "更新系统位置"
        case restore = "恢复上次系统位置"
        var id: Self { self }
    }

    private var rows: [MenuItem] {
        if system {
            let byBundle = eligibleItems
            return systemIDs.compactMap { byBundle[$0] }
        }
        let items = model.orderedShelfItems(order)
        guard order == .custom else { return items }
        var byID = Dictionary(grouping: items, by: \.id)
        let arranged = shelfIDs.compactMap { byID.removeValue(forKey: $0)?.first }
        return arranged + items.filter { byID[$0.id] != nil }
    }

    private var eligibleItems: [String: MenuItem] {
        Dictionary(grouping: model.items, by: \.bundle).compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    private var systemListChanged: Bool {
        let eligible = eligibleItems
        return originalIDs != baseline?.orderedBundles.filter { eligible[$0] != nil }
    }

    private var canMove: Bool { system ? !systemListChanged : order == .custom }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("图标排序").font(.title2.bold())
                Spacer()
                Picker("排序范围", selection: $system) {
                    Text("下拉栏").tag(false)
                    Text("系统菜单栏").tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                .onChange(of: system) { _, value in
                    message = nil
                    if value && baseline == nil { readSystem() }
                }
            }
            if system {
                HStack {
                    Text("仅调整位置唯一的第三方图标").font(.callout)
                    Spacer()
                    if baseline == nil {
                        Button("选择布局文件…", action: selectLayoutFile).controlSize(.small)
                    }
                    Button("重新读取") { readSystem() }.controlSize(.small)
                }
            } else {
                HStack {
                    Picker("下拉栏顺序", selection: $order) {
                        ForEach(ShelfOrder.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    .onChange(of: order) { previous, next in
                        shelfNotice = nil
                        if next == .system { model.readLayout() }
                        if next == .custom && shelfIDs.isEmpty {
                            shelfIDs = model.customOrder.isEmpty ? model.orderedShelfItems(previous).map(\.id) : model.customOrder
                        }
                    }
                    Spacer()
                    if order == .system && model.nativeLayout == nil {
                        Button("选择布局文件…", action: selectLayoutFile).controlSize(.small)
                    } else {
                        Menu("快照") {
                            Button("保存当前顺序") {
                                model.saveOrderSnapshot(rows.map(\.id))
                                shelfNotice = "已保存当前顺序，可从快照恢复。"
                            }.disabled(rows.isEmpty)
                            Button("恢复已保存的顺序") {
                                shelfIDs = model.savedShelfOrder
                                order = .custom
                            }.disabled(model.savedShelfOrder.isEmpty)
                        }
                        .fixedSize().controlSize(.small)
                    }
                }
            }

            let items = rows
            if items.isEmpty {
                ContentUnavailableView(system ? "暂无可调整的系统位置" : "下拉栏暂无项目",
                                       systemImage: "menubar.rectangle")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 10) {
                            if canMove {
                                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            Image(nsImage: model.settingsIcon(for: item)).resizable().frame(width: 22, height: 22)
                            Text(item.name).lineLimit(1)
                            Spacer()
                            if canMove {
                                Button { move(IndexSet(integer: index), to: index - 1) } label: {
                                    Image(systemName: "chevron.up").frame(width: 22, height: 22)
                                }
                                .disabled(index == 0).accessibilityLabel("向前移动" + item.name)
                                Button { move(IndexSet(integer: index), to: index + 2) } label: {
                                    Image(systemName: "chevron.down").frame(width: 22, height: 22)
                                }
                                .disabled(index + 1 == items.count).accessibilityLabel("向后移动" + item.name)
                            }
                        }
                        .buttonStyle(.borderless)
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .moveDisabled(!canMove)
                    }
                    .onMove(perform: move)
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .id(system ? "native" : order.rawValue)
            }

            Text(footer)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34, alignment: .topLeading)
            HStack {
                if system && canRestore {
                    Button("恢复上次位置…") { confirm = .restore }
                }
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button(system ? "关闭" : "取消") { dismiss() }.keyboardShortcut(.cancelAction)
                if system {
                    Button("应用到系统…") { confirm = .apply }
                        .disabled(systemIDs == originalIDs || systemListChanged || baseline == nil)
                } else {
                    Button("应用到下拉栏") {
                        model.setShelfOrder(order, ids: items.map(\.id))
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent).keyboardShortcut(.defaultAction)
                    .disabled(order == .system && model.nativeLayout == nil)
                }
            }
        }
        .padding(22).frame(width: 470, height: 488)
        .disabled(working)
        .interactiveDismissDisabled(working)
        .onAppear {
            order = model.shelfOrder
            if order == .custom { shelfIDs = model.collected.map(\.id) }
            if order == .system { model.readLayout() }
        }
        .alert(item: $confirm) { action in
            Alert(title: Text(action.rawValue + "？"),
                  message: Text(action == .apply
                    ? "将更新 macOS 菜单栏的偏好位置，并自动备份本次调整前的位置。部分应用会在下次显示时采用新位置。"
                    : "将恢复上一次通过 MBAR 调整的系统位置。若相关图标已被重新排列，恢复会停止。"),
                  primaryButton: .default(Text(action.rawValue)) { commit(action) },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private var footer: String {
        if system {
            if let message { return message }
            if systemListChanged { return "运行中的图标已变化，请重新读取后再调整。" }
            return "按从左到右的顺序拖动。应用时将更新系统菜单栏位置，并保存一份可恢复的快照。"
        }
        if let shelfNotice { return shelfNotice }
        switch order {
        case .name: return "下拉栏按应用名称排列。"
        case .system:
            if let issue = model.layoutNotice { return issue + " 当前按名称排列。" }
            let known = Set(model.nativeLayout?.orderedBundles ?? [])
            let eligible = eligibleItems
            let matched = rows.filter { known.contains($0.bundle) && eligible[$0.bundle] != nil }.count
            return "已匹配 \(matched) / \(rows.count) 项。每次打开时读取系统顺序，未匹配项按名称排在末尾。"
        case .custom: return "拖动行或使用箭头调整下拉栏顺序。新项目会排在末尾。"
        }
    }

    private func move(_ offsets: IndexSet, to destination: Int) {
        guard canMove else { return }
        var ids = rows.map { system ? $0.bundle : $0.id }
        guard destination >= 0, destination <= ids.count, offsets.allSatisfy(ids.indices.contains) else { return }
        ids.move(fromOffsets: offsets, toOffset: destination)
        if system { systemIDs = ids; message = nil }
        else { shelfIDs = ids; shelfNotice = nil }
    }

    private func selectLayoutFile() {
        let chooser = NSOpenPanel()
        chooser.title = "选择菜单栏布局文件"
        chooser.message = "请选择此目录中的 com.apple.MenuBar.plist。调整系统位置时会另行确认。"
        chooser.directoryURL = model.layoutURL.deletingLastPathComponent()
        chooser.allowedContentTypes = [.propertyList]
        chooser.allowsMultipleSelection = false
        chooser.canChooseDirectories = false
        chooser.prompt = "读取布局"
        chooser.begin { response in
            guard response == .OK, let selected = chooser.url else { return }
            guard selected.standardizedFileURL == model.layoutURL.standardizedFileURL else {
                let issue = "请选择当前用户菜单栏目录中的 com.apple.MenuBar.plist。"
                if system { message = issue } else { shelfNotice = issue }
                return
            }
            shelfNotice = nil
            if system { readSystem() } else { model.readLayout() }
        }
    }

    private func readSystem() {
        model.readLayout()
        baseline = model.nativeLayout
        let eligible = eligibleItems
        systemIDs = baseline?.orderedBundles.filter { eligible[$0] != nil } ?? []
        originalIDs = systemIDs
        canRestore = FileManager.default.fileExists(atPath: model.layoutService.backup.path)
        message = model.layoutNotice
    }

    private func commit(_ action: Action) {
        guard !working, let baseline else { return }
        guard model.layoutChangesAllowed else { message = "请等待当前菜单、采集或系统布局调整完成。"; return }
        if action == .apply && systemListChanged { message = "图标已变化，请重新读取。"; return }
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                try await model.updateSystemLayout(action == .apply ? systemIDs : nil, expected: baseline)
                readSystem()
                if message == nil { message = "已读回并核对系统位置。部分图标会在下次显示时移动。" }
            } catch {
                canRestore = FileManager.default.fileExists(atPath: model.layoutService.backup.path)
                message = error.localizedDescription
            }
        }
    }
}
