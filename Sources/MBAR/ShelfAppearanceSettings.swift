import AppKit
import MBARCore
import SwiftUI

extension ShelfMaterial {
    var title: String {
        switch self {
        case .color: return L("appearance.solidGradient")
        case .translucent: return L("appearance.translucent")
        case .frosted: return L("appearance.frosted")
        case .liquid: return L("appearance.softGlass")
        case .appleGlass: return L("appearance.appleLiquidGlass")
        case .quietGlass: return L("appearance.quietGlass")
        }
    }
}


enum AppearanceSection: String, CaseIterable {
    case background, foreground, edges
    var title: String {
        switch self {
        case .background: return L("appearance.background")
        case .foreground: return L("appearance.iconsText")
        case .edges: return L("appearance.borderCorners")
        }
    }
}

@MainActor final class ShelfEditorState: ObservableObject {
    @Published var section = AppearanceSection.background
    @Published var previewBackground = PreviewBackground.desktop
}

struct ShelfAppearanceSettings: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var editor: ShelfEditorState
    @State private var choosingPreset = false
    @State private var namingCopy = false
    @State private var deletingPreset: ShelfAppearancePreset?
    @State private var updatingPreset: ShelfAppearancePreset?
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast

    init(model: AppModel) {
        self.model = model
        self.editor = model.shelfEditor
    }

    private var activePreset: ShelfAppearancePreset? {
        model.shelfPresets.first { $0.id == model.selectedShelfPresetID }
    }
    private var current: ShelfAppearance { model.shelfAppearance }
    private var isModified: Bool { activePreset?.appearance != current }

    var body: some View {
        GeometryReader { proxy in
            editorBody(compact: proxy.size.height < 448)
        }
    }

    private func editorBody(compact: Bool) -> some View {
        VStack(spacing: compact ? 9 : 13) {
            HStack(spacing: 8) {
                presetButton
                Spacer(minLength: 2)
                Picker(L("appearance.previewBackground"), selection: $editor.previewBackground) {
                    ForEach(PreviewBackground.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.small)
                .frame(width: AppLanguage.current == .english ? 270 : 220)
                .help(L("appearance.onlyChangesThePreviewChooseCompare"))
            }
            ShelfAppearancePreview(model: model, background: editor.previewBackground, height: compact ? 74 : 108)
            presetActions
            Picker(L("appearance.appearanceOptions"), selection: $editor.section) {
                ForEach(AppearanceSection.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 11) {
                        switch editor.section {
                        case .background: background
                        case .foreground: foreground
                        case .edges: edges
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14).settingsGroup()
                    if reduced || contrast == .increased {
                        Label(reduced ? L("appearance.reduceTransparencyIsOnTheShelf") : L("appearance.increaseContrastIsOnIconsStay"),
                              systemImage: "accessibility")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let notice = contrastNotice {
                        Label(notice, systemImage: "exclamationmark.triangle").font(.callout)
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 2).padding(.bottom, 6)
            }
            .id(editor.section)
        }
        .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 8)
        .onDisappear { model.flushAppearanceChanges() }
        .alert(L("appearance.deleteThisPreset"), isPresented: Binding(get: { deletingPreset != nil }, set: { if !$0 { deletingPreset = nil } }),
               presenting: deletingPreset) { preset in
            Button(L("appearance.delete"), role: .destructive) { model.deleteShelfPreset(preset.id) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { preset in
            Text(L("appearance.deletes0AndSwitchesToNative", preset.displayName))
        }
        .alert(L("appearance.updateThisPreset"), isPresented: Binding(get: { updatingPreset != nil }, set: { if !$0 { updatingPreset = nil } }),
               presenting: updatingPreset) { preset in
            Button(L("appearance.update")) { model.updateShelfPreset(preset.id) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { preset in
            Text(L("appearance.theCurrentAppearanceWillReplaceThe", preset.displayName))
        }
    }

    private var presetButton: some View {
        Button { choosingPreset.toggle() } label: {
            HStack(spacing: 7) {
                PresetSwatch(appearance: current)
                Text(activePreset?.displayName ?? L("presets.title")).font(.headline).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .frame(minHeight: 26)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("appearance.switchPresets"))
        .accessibilityValue(activePreset?.displayName ?? "")
        .help(L("appearance.switchPresets"))
        .popover(isPresented: $choosingPreset, arrowEdge: .bottom) {
            PresetPicker(model: model) { id in
                model.selectShelfPreset(id)
                choosingPreset = false
            }
        }
    }

    private var presetActions: some View {
        HStack(spacing: 8) {
            if isModified {
                Text(L("appearance.modified")).foregroundStyle(.secondary)
                Button(L("appearance.resetToPreset")) { model.selectShelfPreset(model.selectedShelfPresetID) }
                    .help(L("appearance.discardAdjustmentsAndRestoreThisPreset"))
            } else {
                Text(current.material.title).foregroundStyle(.secondary)
            }
            Spacer()
            if let preset = activePreset, preset.isCustom {
                Button(L("appearance.updatePreset")) { updatingPreset = preset }.disabled(!isModified)
                Button { deletingPreset = preset } label: { Image(systemName: "trash") }
                    .help(L("appearance.deletePreset")).accessibilityLabel(L("appearance.deletePreset"))
            }
            Button(L("appearance.saveAsNewPreset")) { namingCopy = true }
                .popover(isPresented: $namingCopy, arrowEdge: .bottom) {
                    PresetNameEditor(name: suggestedCopyName, existingNames: model.shelfPresets.flatMap(\.reservedNames),
                                     cancel: { namingCopy = false }, save: { name in
                        model.saveShelfPreset(named: name)
                        namingCopy = false
                    })
                }
        }.font(.callout).controlSize(.small).frame(minHeight: 22)
    }

    private var suggestedCopyName: String {
        let base = (activePreset?.displayName ?? L("pane.appearance")) + L("appearance.copy")
        let names = Set(model.shelfPresets.flatMap(\.reservedNames))
        var candidate = base
        var suffix = 2
        while names.contains(candidate) {
            candidate = "\(base) \(suffix)"
            suffix += 1
        }
        return candidate
    }

    private func value<T>(_ key: WritableKeyPath<ShelfAppearance, T>, continuous: Bool = false) -> Binding<T> {
        Binding(get: { model.shelfAppearance[keyPath: key] }, set: { next in
            var updated = model.shelfAppearance
            updated[keyPath: key] = next
            if key == \ShelfAppearance.tint, updated.material != .color, updated.intensity == 0 {
                updated.intensity = 0.35
            }
            model.setShelfAppearance(updated, continuous: continuous)
        })
    }

    private var material: Binding<ShelfMaterial> {
        Binding(get: { current.material }, set: { next in
            var updated = current
            if next == .quietGlass && !updated.material.usesGlassForeground { updated.enhancesLegibility = true }
            updated.material = next
            model.setShelfAppearance(updated)
        })
    }

    @ViewBuilder private var background: some View {
        GridRow {
            Text(L("appearance.material"))
            HStack {
                Picker(L("appearance.material"), selection: material) {
                    ForEach(ShelfMaterial.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().frame(width: AppLanguage.current == .english ? 186 : 162)
                Spacer()
                if current.material.usesGlassForeground {
                    Toggle(L("appearance.improveReadability"), isOn: value(\.enhancesLegibility))
                        .help(L("appearance.softenTextBehindTheGlassA"))
                }
            }
        }
        if current.material == .color {
            GridRow {
                Text(L("appearance.fill"))
                Picker(L("appearance.fill"), selection: value(\.gradient)) {
                    Text(L("appearance.solid")).tag(ShelfGradient.none)
                    Text(L("appearance.horizontal")).tag(ShelfGradient.horizontal)
                    Text(L("appearance.vertical")).tag(ShelfGradient.vertical)
                    Text(L("appearance.diagonal")).tag(ShelfGradient.diagonal)
                }.pickerStyle(.segmented).labelsHidden()
            }
            colorRow(current.gradient == .none ? L("appearance.backgroundColor") : L("appearance.startColor"), \.tint)
            if current.gradient != .none { colorRow(L("appearance.endColor"), \.endTint) }
        } else {
            colorRow(L("studio.tint"), \.tint)
            adjustment(L("appearance.tintStrength"), value: \.intensity)
            if current.material.usesGlassForeground {
                adjustment(L("appearance.frosting"), value: \.frostAmount)
            }
        }
        adjustment(L("appearance.backgroundOpacity"), value: \.backgroundOpacity)
            .disabled(reduced || contrast == .increased)
    }

    @ViewBuilder private var foreground: some View {
        GridRow {
            Text(L("appearance.foreground"))
            Picker(L("appearance.foreground"), selection: value(\.iconTreatment)) {
                Text(L("appearance.auto")).tag(ShelfIconTreatment.automatic)
                Text(L("appearance.system")).tag(ShelfIconTreatment.system)
                Text(L("appearance.black")).tag(ShelfIconTreatment.darkInk)
                Text(L("appearance.white")).tag(ShelfIconTreatment.lightInk)
                Text(L("appearance.custom")).tag(ShelfIconTreatment.custom)
            }
            .pickerStyle(.segmented).labelsHidden()
            .help(L("appearance.autoPicksBlackOrWhiteFor"))
        }
        if current.iconTreatment == .custom { colorRow(L("appearance.custom"), \.iconTint) }
        if current.samplesBackground && !reduced {
            GridRow {
                Text(L("appearance.autoColor"))
                Picker(L("appearance.automaticColorScope"), selection: value(\.wholeShelfInk)) {
                    Text(L("appearance.wholeShelf")).tag(true)
                    Text(L("appearance.perItem")).tag(false)
                }.labelsHidden().pickerStyle(.segmented)
                    .help(L("appearance.wholeShelfPicksOneColorFor"))
            }
        }
        adjustment(L("appearance.iconOpacity"), value: \.iconOpacity, range: ShelfAppearance.iconOpacityRange)
            .disabled(contrast == .increased)
        GridRow {
            Text(L("appearance.colorArtwork"))
            HStack(spacing: 5) {
                Picker(L("appearance.colorArtwork"), selection: value(\.monochrome)) {
                    Text(L("icon.originalColors")).tag(false)
                    Text(L("appearance.monochrome")).tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                InfoButton(label: L("appearance.aboutMonochromeIcons"), detail: L("appearance.monochromeAppliesTheForegroundColorTo"))
            }
        }
        GridRow {
            Color.clear.frame(width: 0, height: 0)
            HStack {
                Text(L("appearance.size0", model.shelfIconScale.formatted(.percent))).foregroundStyle(.secondary)
                Button(L("appearance.adjustSizeSpacing")) { model.settingsPane = .shelf }.buttonStyle(.link)
            }.font(.callout)
        }
    }

    @ViewBuilder private var edges: some View {
        adjustment(L("appearance.cornerRadius"), value: \.cornerRadius, range: ShelfAppearance.radiusRange, unit: "pt")
        GridRow {
            Text(L("appearance.border"))
            Picker(L("appearance.border"), selection: value(\.border)) {
                Text(L("appearance.auto")).tag(ShelfBorder.automatic)
                Text(L("studio.none")).tag(ShelfBorder.none)
                Text(L("appearance.custom")).tag(ShelfBorder.custom)
            }.labelsHidden().pickerStyle(.segmented)
                .help(L("appearance.turningOffTheBorderRemovesThe"))
        }
        if current.border == .custom {
            colorRow(L("appearance.borderColor"), \.borderTint)
            adjustment(L("appearance.borderOpacity"), value: \.borderOpacity)
        }
    }

    private func colorRow(_ label: String, _ key: WritableKeyPath<ShelfAppearance, ShelfTint>) -> some View {
        GridRow {
            Text(label)
            ShelfColorControl(label: label, tint: value(key, continuous: true)).id(key)
        }
    }

    private func adjustment(_ label: String, value key: WritableKeyPath<ShelfAppearance, Double>,
                            range: ClosedRange<Double> = 0...1, unit: String? = nil) -> some View {
        let binding = value(key, continuous: true)
        let raw = binding.wrappedValue
        let display = unit.map { raw.formatted() + " " + $0 } ?? raw.formatted(.percent)
        return GridRow {
            Text(label)
            HStack(spacing: 9) {
                ShelfValueSlider(label: label, range: range, value: raw, keyboardStep: unit == nil ? 0.01 : 1, unit: unit) {
                    binding.wrappedValue = unit == nil ? ($0 * 100).rounded() / 100 : $0.rounded()
                }.frame(maxWidth: .infinity)
                Text(display).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: 46, alignment: .trailing)
            }
        }
    }

    private var contrastNotice: String? {
        if current.iconOpacity < 0.40 && contrast != .increased { return L("appearance.iconsMayBeFaintCheckThem") }
        if current.material == .color && current.gradient == .none && current.opacity == 1 {
            let ink: ShelfTint
            switch current.iconTreatment {
            case .custom: ink = current.iconTint
            case .darkInk: ink = .black
            case .lightInk: ink = .white
            default: return nil
            }
            let paper = current.tint.luminance
            let symbol = current.tint.mixed(with: ink, amount: current.iconOpacity).luminance
            if (max(paper, symbol) + 0.05) / (min(paper, symbol) + 0.05) < 3 {
                return L("appearance.lowContrastTryAutoForThe")
            }
        }
        return nil
    }
}

private struct PresetSwatch: View {
    let appearance: ShelfAppearance
    var body: some View {
        let gradient = appearance.material == .color && appearance.gradient != .none
        let colors = gradient ? [appearance.tint.color, appearance.endTint.color] : [appearance.tint.color]
        let symbol = appearance.iconTreatment == .custom ? appearance.iconTint.color
            : (appearance.tint.luminance < 0.179 ? Color.white : Color.black)
        RoundedRectangle(cornerRadius: 6)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.12), lineWidth: 1))
            .overlay(Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)).foregroundStyle(symbol))
            .frame(width: 28, height: 19).accessibilityHidden(true)
    }
}

private struct PresetPicker: View {
    @ObservedObject var model: AppModel
    let select: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("presets.title")).font(.headline)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(model.shelfPresets) { preset in
                            let selected = preset.id == model.selectedShelfPresetID
                            Button { select(preset.id) } label: {
                                HStack(spacing: 7) {
                                    PresetSwatch(appearance: preset.appearance)
                                    Text(preset.displayName).lineLimit(1)
                                    Spacer(minLength: 0)
                                    if selected { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Color.mbarAccent) }
                                }
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(selected ? Color.teal.opacity(0.14) : Color.primary.opacity(0.045),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(preset.displayName + " · " + preset.appearance.material.title)
                            .accessibilityLabel(preset.displayName)
                            .accessibilityValue(preset.appearance.material.title)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(2)
                }
                .frame(height: CGFloat(min(6, (model.shelfPresets.count + 2) / 3)) * 44)
                .onAppear { reader.scrollTo(model.selectedShelfPresetID) }
            }
        }
        .padding(14).frame(width: AppLanguage.current == .english ? 542 : 462)
    }
}

private struct PresetNameEditor: View {
    @State var name: String
    let existingNames: [String]
    let cancel: () -> Void
    let save: (String) -> Void
    @FocusState private var nameHasFocus: Bool

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = existingNames.contains { $0.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
        let canSave = !trimmed.isEmpty && !duplicate
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("appearance.newPresetName")).font(.headline)
            TextField(L("appearance.name"), text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameHasFocus)
                .onSubmit { if canSave { save(trimmed) } }
            if duplicate { Text(L("appearance.thatNameIsAlreadyInUse")).font(.caption).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button(L("common.cancel"), action: cancel).keyboardShortcut(.cancelAction)
                Button(L("appearance.save")) { save(trimmed) }.keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }
        .padding(14)
        .frame(width: 230)
        .onAppear { nameHasFocus = true }
    }

}
