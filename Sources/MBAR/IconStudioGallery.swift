import AppKit
import MBARCore
import SwiftUI

struct IconStudioGallery: View {
    @ObservedObject var library: IconStudioLibrary
    let bundle: String
    let source: NSImage?
    let draft: IconRecipe
    let isValid: Bool
    @Binding var personal: Bool
    @Binding var notice: String?
    let select: (IconRecipe) -> Void

    @State private var filter = ""
    @State private var managing: IconStudioLibrary.Entry?
    @State private var replacing: IconStudioLibrary.Entry?
    @State private var removing: IconStudioLibrary.Entry?

    private var results: [IconStudioLibrary.Entry] {
        let term = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? library.entries : library.entries.filter { $0.name.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Picker(L("library.title"), selection: $personal) {
                    Text(L("library.presets")).tag(false)
                    Text(L("library.mine", library.entries.count)).tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize().controlSize(.small)
                Spacer()
                if personal && !library.entries.isEmpty {
                    TextField(L("library.search"), text: $filter)
                        .textFieldStyle(.roundedBorder).controlSize(.small).frame(width: 185)
                } else if !personal {
                    Text(L("library.previewTip")).font(.caption).foregroundStyle(.secondary)
                }
            }
            if personal {
                if results.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: library.entries.isEmpty ? "square.stack.3d.up" : "magnifyingglass")
                            .font(.title).foregroundStyle(.secondary)
                        Text(library.entries.isEmpty ? L("library.empty") : L("library.noResults"))
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: 175)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(results) { entry in savedCard(entry) }
                    }
                }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(IconStudioPreset.all(bundle: bundle)) { preset in
                        StudioCard(name: preset.title, recipe: preset.recipe, source: nil, selected: draft == preset.recipe) {
                            select(preset.recipe)
                        }
                    }
                }
            }
        }
        .sheet(item: $managing) { entry in
            IconStudioNameEditor(library: library, name: entry.name, editing: entry, save: { title in
                try library.rename(entry, to: title)
            })
        }
        .alert(L("library.replaceTitle"), isPresented: isPresent($replacing), presenting: replacing) { entry in
            Button(L("library.replace"), role: .destructive) {
                do { try library.replace(entry, with: draft, bundle: bundle, source: source); notice = L("library.updated", entry.name) }
                catch { notice = error.localizedDescription }
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { entry in
            Text(L("library.replaceNote", entry.name))
        }
        .alert(L("library.removeTitle"), isPresented: isPresent($removing), presenting: removing) { entry in
            Button(L("library.remove"), role: .destructive) {
                do { try library.remove(entry); notice = L("library.removed", entry.name) }
                catch { notice = error.localizedDescription }
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { entry in
            Text(L("library.removeNote", entry.name))
        }
    }

    private func isPresent(_ value: Binding<IconStudioLibrary.Entry?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func savedCard(_ entry: IconStudioLibrary.Entry) -> some View {
        StudioCard(name: entry.name, recipe: entry.recipe, source: source, selected: draft == entry.recipe) {
            select(entry.recipe)
        }
        .overlay(alignment: .topTrailing) {
            Menu {
                Button(L("library.renameMenu")) { managing = entry }
                Button(L("library.replaceMenu")) { replacing = entry }
                    .disabled(!isValid || draft == entry.recipe)
                Divider()
                Button(L("library.removeMenu"), role: .destructive) { removing = entry }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 21, height: 21)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(3)
            .accessibilityLabel(L("library.manage", entry.name))
        }
    }
}

private struct StudioCard: View {
    let name: String
    let recipe: IconRecipe
    let source: NSImage?
    let selected: Bool
    let select: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var hovered = false

    private var title: String {
        let label: String
        switch recipe.state {
        case .still: label = L("studio.static")
        case .toggle: label = L("studio.localToggle")
        case .keepAwake: label = L("studio.sleepStatus")
        case .press: label = L("studio.press")
        case .hover: label = L("studio.hover")
        }
        return [name, label].joined(separator: " · ")
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let background = ShelfAppearance(material: .color, tint: scheme == .dark ? .black : .white, intensity: 0, opacity: 1)
        var sample = recipe
        // Only the card under the pointer plays. Even "Always" stays parked in the grid.
        if !hovered { sample.motion = .none }
        return Button(action: select) {
            VStack(spacing: 5) {
                WorkshopGlyph(recipe: sample, active: hovered && sample.state != .still, hovered: hovered,
                              source: source, appearance: background, style: .init())
                    .frame(width: 25, height: 25)
                Text(name).lineLimit(1).truncationMode(.middle).font(.caption)
            }
            .padding(.horizontal, 5).frame(maxWidth: .infinity, minHeight: 64)
            .background(selected ? Color.mbarAccent.opacity(0.12) : Color.primary.opacity(hovered ? 0.09 : 0.04), in: shape)
            .overlay(shape.strokeBorder(selected ? Color.mbarAccent : Color.clear, lineWidth: 1))
            .overlay(alignment: .topLeading) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mbarAccent).font(.caption).padding(5) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(title).accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovered = $0 }
    }
}

struct IconStudioNameEditor: View {
    @ObservedObject var library: IconStudioLibrary
    @State var name: String
    var editing: IconStudioLibrary.Entry?
    let save: (String) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @FocusState private var focused: Bool

    private var warning: String? {
        do { _ = try library.validatedName(name, excluding: editing?.id); return nil }
        catch { return error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editing == nil ? L("library.saveTitle") : L("library.renameTitle")).font(.headline)
            TextField(L("library.name"), text: $name).textFieldStyle(.roundedBorder).focused($focused)
                .onChange(of: name) { _, _ in errorMessage = nil }
            Text(errorMessage ?? warning ?? L("library.portable"))
                .fixedSize(horizontal: false, vertical: true).font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(editing == nil ? L("library.save") : L("library.rename")) {
                    do { try save(name); dismiss() }
                    catch { errorMessage = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
                    .disabled(warning != nil || name.trimmingCharacters(in: .whitespacesAndNewlines) == editing?.name)
            }
        }
        .onAppear { focused = true }
        .padding(18).frame(width: 360)
    }
}
