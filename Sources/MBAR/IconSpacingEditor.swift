import MBARCore
import SwiftUI

struct SpacingDraft: Equatable {
    var shelf: Int
    var menu: Int
    var linked: Bool
    var editMenu = false

    init(shelf: ShelfSpacing, linked: Bool, snapshot: MenuSpacingSnapshot? = nil) {
        self.shelf = shelf.value
        self.menu = snapshot?.preview ?? 16
        self.linked = linked && snapshot?.host == .uniform(shelf.value)
    }

    mutating func link(_ value: Bool) {
        linked = value
        if value { setMenu(shelf) }
    }

    mutating func setShelf(_ value: Int) {
        shelf = ShelfSpacing(value).value
        if linked { setMenu(shelf) }
    }

    mutating func setMenu(_ value: Int) {
        menu = ShelfSpacing(value).value
        editMenu = true
        if linked { shelf = menu }
    }

    func changesMenu(_ snapshot: MenuSpacingSnapshot?) -> Bool {
        guard let snapshot else { return false }
        return editMenu && snapshot.host != .uniform(menu)
    }
}

struct IconSpacingEditor: View {
    @ObservedObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SpacingDraft
    @State private var status: MenuBarSpacingService.Status?
    @State private var busy = false
    @State private var message: String?
    @State private var confirming = false
    @State private var restoring = false

    init(model: AppModel) {
        self.model = model
        _draft = State(initialValue: .init(shelf: model.shelfSpacing, linked: false))
    }

    private var changesMenu: Bool { draft.changesMenu(status?.snapshot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("spacing.title")).font(.title2.bold())
                Spacer()
                Picker(L("spacing.mode"), selection: Binding(get: { draft.linked }, set: { draft.link($0) })) {
                    Text(L("spacing.separate")).tag(false)
                    Label(L("spacing.linked"), systemImage: "link").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().disabled(status == nil)
            }
            VStack(spacing: 12) {
                preview(title: L("spacing.shelf"), value: draft.shelf, shelf: true)
                if !draft.linked {
                    slider(L("spacing.shelf"), draft.shelf, native: false, change: { draft.setShelf($0) })
                }
                Divider()
                preview(title: L("spacing.menu"), value: draft.menu, shelf: false)
                slider(draft.linked ? L("spacing.both") : L("spacing.menu"), draft.menu, native: !draft.linked, change: { draft.setMenu($0) })
                    .disabled(status == nil)
                if let current = status?.snapshot.effective {
                    Text(current.spacing.map { L("spacing.current", $0) } ?? L("spacing.default"))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .foregroundStyle(.secondary).font(.caption)
                }
            }.padding(15).settingsGroup()
            Label(L("spacing.hint"), systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let message {
                HStack {
                    Text(message).fixedSize(horizontal: false, vertical: true).font(.callout)
                    Spacer()
                    Button(L("spacing.reload")) { Task { await load() } }.controlSize(.small)
                }
            }
            HStack {
                Button(L("spacing.restore")) { restoring = true; confirming = true }
                    .disabled(status?.original == nil)
                    .help(L("spacing.restoreHint"))
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(changesMenu ? L("spacing.review") : L("spacing.done")) {
                    if changesMenu { restoring = false; confirming = true }
                    else { applyLocal() }
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Color.mbarAccent)
            }
        }
        .padding(20).frame(width: 548).disabled(busy)
        .interactiveDismissDisabled(busy)
        .task { await load() }
        .alert(restoring ? L("spacing.confirmRestore") : L("spacing.confirmApply", draft.menu), isPresented: $confirming) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(restoring ? L("spacing.undo") : L("spacing.apply")) { commit() }
        } message: {
            Text(restoring ? L("spacing.restoreDetail") : L("spacing.applyDetail"))
        }
    }

    private func preview(title: String, value: Int, shelf: Bool) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            HStack(spacing: CGFloat(value)) {
                ForEach(["cloud.fill", "cup.and.saucer", "fanblades", "bolt.fill", "moon.stars.fill", "display"], id: \.self) { symbol in
                    Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                        .frame(width: shelf ? 24 : 20, height: 26)
                }
            }
            .foregroundStyle(shelf ? Color.mbarAccent : Color.primary)
            .padding(.vertical, 4).padding(.horizontal, 12)
            .background(shelf ? Color.mbarAccent.opacity(0.10) : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: shelf ? 16 : 7))
            .accessibilityHidden(true)
            Text(L("spacing.points", value)).monospacedDigit().frame(width: 51, alignment: .trailing)
        }
    }

    private func slider(_ title: String, _ value: Int, native: Bool, change: @escaping (Int) -> Void) -> some View {
        HStack {
            Menu {
                Button(L("layout.compact")) { change(native ? 4 : 1) }
                Button(L("studio.standard")) { change(native ? 16 : 4) }
                Button(L("layout.roomy")) { change(native ? 24 : 9) }
            } label: {
                Label(L("spacing.presets"), systemImage: "slider.horizontal.3")
            }.controlSize(.small).fixedSize().accessibilityLabel(L("spacing.for", title))
            ShelfValueSlider(label: title, range: Double(ShelfSpacing.range.lowerBound)...Double(ShelfSpacing.range.upperBound),
                             value: Double(value), keyboardStep: 1, unit: "pt") { change(Int($0.rounded())) }
            Stepper(title, value: Binding(get: { value }, set: change), in: ShelfSpacing.range)
                .labelsHidden().fixedSize().controlSize(.small)
        }
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            let current = try await model.menuSpacing.status()
            status = current
            draft = .init(shelf: model.shelfSpacing, linked: model.linkSpacing, snapshot: current.snapshot)
            message = nil
        } catch {
            status = nil
            draft.link(false)
            message = error.localizedDescription
        }
    }

    private func commit() {
        guard !busy, let expected = status?.snapshot else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                status = try await model.menuSpacing.apply(restoring ? nil : draft.menu, expected: expected)
                if restoring {
                    model.linkSpacing = false
                    draft = .init(shelf: model.shelfSpacing, linked: false, snapshot: status?.snapshot)
                    message = L("spacing.restored")
                } else { applyLocal() }
            } catch { message = error.localizedDescription }
        }
    }

    private func applyLocal() {
        model.shelfSpacing = .init(draft.shelf)
        model.linkSpacing = draft.linked
        dismiss()
    }
}
