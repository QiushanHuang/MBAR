import MBARCore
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
        case apply, restore
        var id: Self { self }
        var title: String {
            switch self {
            case .apply: return L("editor.updateSystemPositions")
            case .restore: return L("editor.restorePreviousPositions")
            }
        }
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
                Text(L("editor.iconOrder")).font(.title2.bold())
                Spacer()
                Picker(L("editor.reorder"), selection: $system) {
                    Text(L("pane.shelf")).tag(false)
                    Text(L("editor.systemMenuBar")).tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
                .onChange(of: system) { _, value in
                    message = nil
                    if value && baseline == nil { readSystem() }
                }
            }
            if system {
                HStack {
                    Text(L("editor.onlyThirdPartyIconsWithUnique")).font(.callout)
                    Spacer()
                    if baseline == nil {
                        Button(L("editor.chooseLayoutFile"), action: selectLayoutFile).controlSize(.small)
                    }
                    Button(L("editor.reload")) { readSystem() }.controlSize(.small)
                }
            } else {
                HStack {
                    Picker(L("editor.shelfOrder"), selection: $order) {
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
                        Button(L("editor.chooseLayoutFile"), action: selectLayoutFile).controlSize(.small)
                    } else {
                        Menu(L("editor.snapshot")) {
                            Button(L("editor.saveCurrentOrder")) {
                                model.saveOrderSnapshot(rows.map(\.id))
                                shelfNotice = L("editor.orderSavedRestoreItFromSnapshot")
                            }.disabled(rows.isEmpty)
                            Button(L("editor.restoreSavedOrder")) {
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
                ContentUnavailableView(system ? L("editor.noSystemPositionsAvailableToEdit") : L("editor.theShelfIsEmpty"),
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
                                .disabled(index == 0).accessibilityLabel(L("editor.moveUp") + item.name)
                                Button { move(IndexSet(integer: index), to: index + 2) } label: {
                                    Image(systemName: "chevron.down").frame(width: 22, height: 22)
                                }
                                .disabled(index + 1 == items.count).accessibilityLabel(L("editor.moveDown") + item.name)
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
                    Button(L("editor.restorePositions")) { confirm = .restore }
                }
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button(system ? L("common.close") : L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                if system {
                    Button(L("editor.applyToSystem")) { confirm = .apply }
                        .disabled(systemIDs == originalIDs || systemListChanged || baseline == nil)
                } else {
                    Button(L("studio.applyToShelf")) {
                        model.setShelfOrder(order, ids: items.map(\.id))
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent).keyboardShortcut(.defaultAction)
                    .disabled(order == .system && model.nativeLayout == nil)
                }
            }
        }
        .padding(22).frame(width: AppLanguage.current == .english ? 566 : 470, height: 488)
        .disabled(working)
        .interactiveDismissDisabled(working)
        .onAppear {
            order = model.shelfOrder
            if order == .custom { shelfIDs = model.collected.map(\.id) }
            if order == .system { model.readLayout() }
        }
        .alert(item: $confirm) { action in
            Alert(title: Text(action.title + L("punctuation.question")),
                  message: Text(action == .apply
                    ? L("editor.thisUpdatesTheMacOSMenuBar")
                    : L("editor.restoresTheLastPositionsChangedBy")),
                  primaryButton: .default(Text(action.title)) { commit(action) },
                  secondaryButton: .cancel(Text(L("common.cancel"))))
        }
    }

    private var footer: String {
        if system {
            if let message { return message }
            if systemListChanged { return L("editor.runningItemsChangedReloadBeforeEditing") }
            return L("editor.dragToReorderFromLeftTo")
        }
        if let shelfNotice { return shelfNotice }
        switch order {
        case .name: return L("editor.theShelfListsAppsByName")
        case .system:
            if let issue = model.layoutNotice { return issue + L("editor.sortedByNameForNow") }
            let known = Set(model.nativeLayout?.orderedBundles ?? [])
            let eligible = eligibleItems
            let matched = rows.filter { known.contains($0.bundle) && eligible[$0.bundle] != nil }.count
            return L("editor.matched0Of1TheShelf", matched, rows.count)
        case .custom: return L("editor.dragRowsOrUseTheArrows")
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
        chooser.title = L("editor.chooseMenuBarLayout")
        chooser.message = L("editor.selectComAppleMenuBarPlistIn")
        chooser.directoryURL = model.layoutURL.deletingLastPathComponent()
        chooser.allowedContentTypes = [.propertyList]
        chooser.allowsMultipleSelection = false
        chooser.canChooseDirectories = false
        chooser.prompt = L("editor.readLayout")
        chooser.begin { response in
            guard response == .OK, let selected = chooser.url else { return }
            guard selected.standardizedFileURL == model.layoutURL.standardizedFileURL else {
                let issue = L("editor.selectComAppleMenuBarPlistInDetail")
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
        guard model.layoutChangesAllowed else { message = L("editor.waitForTheOpenMenuCapture"); return }
        if action == .apply && systemListChanged { message = L("editor.theItemsChangedReloadTheLayout"); return }
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                try await model.updateSystemLayout(action == .apply ? systemIDs : nil, expected: baseline)
                readSystem()
                if message == nil { message = L("editor.systemPositionsVerifiedSomeIconsMay") }
            } catch {
                canRestore = FileManager.default.fileExists(atPath: model.layoutService.backup.path)
                message = error.localizedDescription
            }
        }
    }
}
