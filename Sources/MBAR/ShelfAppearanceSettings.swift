import AppKit
import MBARCore
import SwiftUI

extension ShelfMaterial {
    var title: String {
        switch self {
        case .color: return "纯色与渐变"
        case .translucent: return "半透明"
        case .frosted: return "毛玻璃"
        case .liquid: return "柔光玻璃"
        case .appleGlass: return "苹果液态玻璃"
        case .quietGlass: return "静透玻璃"
        }
    }
}


enum AppearanceSection: String, CaseIterable {
    case background = "背景"
    case foreground = "图标与文字"
    case edges = "边框与圆角"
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
                Picker("预览背景", selection: $editor.previewBackground) {
                    ForEach(PreviewBackground.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.small)
                .frame(width: 220)
                .help("只切换预览背景。选择“对照”同时检查深色和浅色。")
            }
            ShelfAppearancePreview(model: model, background: editor.previewBackground, height: compact ? 74 : 108)
            presetActions
            Picker("外观选项", selection: $editor.section) {
                ForEach(AppearanceSection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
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
                        Label(reduced ? "系统已开启“减少透明度”，背景将使用不透明底色。" : "系统已开启“增强对比度”，图标会保持不透明，并显示轮廓。",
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
        .alert("删除这个预设？", isPresented: Binding(get: { deletingPreset != nil }, set: { if !$0 { deletingPreset = nil } }),
               presenting: deletingPreset) { preset in
            Button("删除", role: .destructive) { model.deleteShelfPreset(preset.id) }
            Button("取消", role: .cancel) {}
        } message: { preset in
            Text("将移除「\(preset.name)」并切换到「原生雾面」。此操作无法撤销。")
        }
        .alert("更新预设？", isPresented: Binding(get: { updatingPreset != nil }, set: { if !$0 { updatingPreset = nil } }),
               presenting: updatingPreset) { preset in
            Button("更新") { model.updateShelfPreset(preset.id) }
            Button("取消", role: .cancel) {}
        } message: { preset in
            Text("当前外观将替换「\(preset.name)」中原来保存的设置。")
        }
    }

    private var presetButton: some View {
        Button { choosingPreset.toggle() } label: {
            HStack(spacing: 7) {
                PresetSwatch(appearance: current)
                Text(activePreset?.name ?? "外观预设").font(.headline).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .frame(minHeight: 26)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换外观预设")
        .accessibilityValue(activePreset?.name ?? "")
        .help("切换外观预设")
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
                Text("已调整").foregroundStyle(.secondary)
                Button("还原为预设") { model.selectShelfPreset(model.selectedShelfPresetID) }
                    .help("放弃当前调整，恢复该预设的外观")
            } else {
                Text(current.material.title).foregroundStyle(.secondary)
            }
            Spacer()
            if let preset = activePreset, preset.isCustom {
                Button("更新此预设") { updatingPreset = preset }.disabled(!isModified)
                Button { deletingPreset = preset } label: { Image(systemName: "trash") }
                    .help("删除当前预设").accessibilityLabel("删除当前预设")
            }
            Button("存为新预设…") { namingCopy = true }
                .popover(isPresented: $namingCopy, arrowEdge: .bottom) {
                    PresetNameEditor(name: suggestedCopyName, existingNames: model.shelfPresets.map(\.name),
                                     cancel: { namingCopy = false }, save: { name in
                        model.saveShelfPreset(named: name)
                        namingCopy = false
                    })
                }
        }.font(.callout).controlSize(.small).frame(minHeight: 22)
    }

    private var suggestedCopyName: String {
        let base = (activePreset?.name ?? "外观") + " 副本"
        let names = Set(model.shelfPresets.map(\.name))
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
            Text("材质")
            HStack {
                Picker("材质", selection: material) {
                    ForEach(ShelfMaterial.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden().frame(width: 162)
                Spacer()
                if current.material.usesGlassForeground {
                    Toggle("增强可读性", isOn: value(\.enhancesLegibility))
                        .help("弱化透过玻璃的文字。指定前景颜色时也会调整玻璃明暗。")
                }
            }
        }
        if current.material == .color {
            GridRow {
                Text("填充方式")
                Picker("填充方式", selection: value(\.gradient)) {
                    Text("纯色").tag(ShelfGradient.none)
                    Text("横向渐变").tag(ShelfGradient.horizontal)
                    Text("纵向渐变").tag(ShelfGradient.vertical)
                    Text("斜向渐变").tag(ShelfGradient.diagonal)
                }.pickerStyle(.segmented).labelsHidden()
            }
            colorRow(current.gradient == .none ? "背景颜色" : "起始颜色", \.tint)
            if current.gradient != .none { colorRow("结束颜色", \.endTint) }
        } else {
            colorRow("着色", \.tint)
            adjustment("着色强度", value: \.intensity)
            if current.material.usesGlassForeground {
                adjustment("磨砂强度", value: \.frostAmount)
            }
        }
        adjustment("背景不透明度", value: \.backgroundOpacity)
            .disabled(reduced || contrast == .increased)
    }

    @ViewBuilder private var foreground: some View {
        GridRow {
            Text("前景颜色")
            Picker("前景颜色", selection: value(\.iconTreatment)) {
                Text("自动").tag(ShelfIconTreatment.automatic)
                Text("随系统").tag(ShelfIconTreatment.system)
                Text("黑色").tag(ShelfIconTreatment.darkInk)
                Text("白色").tag(ShelfIconTreatment.lightInk)
                Text("自选色").tag(ShelfIconTreatment.custom)
            }
            .pickerStyle(.segmented).labelsHidden()
            .help("自动根据材质或背景明暗选择黑白。随系统在浅色外观用黑色、深色外观用白色。")
        }
        if current.iconTreatment == .custom { colorRow("自选色", \.iconTint) }
        if current.samplesBackground && !reduced {
            GridRow {
                Text("自动取色")
                Picker("自动取色范围", selection: value(\.wholeShelfInk)) {
                    Text("整栏同色").tag(true)
                    Text("逐项适应").tag(false)
                }.labelsHidden().pickerStyle(.segmented)
                    .help("整栏同色根据整个下拉栏选择黑或白。背景明暗反差很大时，可逐项适应。")
            }
        }
        adjustment("图标不透明度", value: \.iconOpacity, range: ShelfAppearance.iconOpacityRange)
            .disabled(contrast == .increased)
        GridRow {
            Text("原彩图标")
            HStack(spacing: 5) {
                Picker("原彩图标", selection: value(\.monochrome)) {
                    Text("保留原色").tag(false)
                    Text("统一单色").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                InfoButton(label: "统一单色说明", detail: "统一单色会让原彩图标和手选原图也跟随前景色，保留明暗层次。彩色状态标识可能难以区分。切回“保留原色”即可恢复，源文件不会更改。")
            }
        }
        GridRow {
            Color.clear.frame(width: 0, height: 0)
            HStack {
                Text("大小 \(model.shelfIconScale.formatted(.percent))").foregroundStyle(.secondary)
                Button("调整大小与间距…") { model.settingsPane = .shelf }.buttonStyle(.link)
            }.font(.callout)
        }
    }

    @ViewBuilder private var edges: some View {
        adjustment("圆角半径", value: \.cornerRadius, range: ShelfAppearance.radiusRange, unit: "pt")
        GridRow {
            Text("边框")
            Picker("边框", selection: value(\.border)) {
                Text("自动").tag(ShelfBorder.automatic)
                Text("无").tag(ShelfBorder.none)
                Text("自选色").tag(ShelfBorder.custom)
            }.labelsHidden().pickerStyle(.segmented)
                .help("玻璃本身的折射亮边由材质生成，关闭边框只移除额外描边。")
        }
        if current.border == .custom {
            colorRow("边框颜色", \.borderTint)
            adjustment("边框不透明度", value: \.borderOpacity)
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
        if current.iconOpacity < 0.40 && contrast != .increased { return "图标可能很淡，建议在深浅背景上检查可读性。" }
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
                return "图标与背景对比度较低，可将前景颜色改为“自动”或提高图标不透明度。"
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
            Text("外观预设").font(.headline)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        ForEach(model.shelfPresets) { preset in
                            let selected = preset.id == model.selectedShelfPresetID
                            Button { select(preset.id) } label: {
                                HStack(spacing: 7) {
                                    PresetSwatch(appearance: preset.appearance)
                                    Text(preset.name).lineLimit(1)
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
                            .help(preset.name + " · " + preset.appearance.material.title)
                            .accessibilityLabel(preset.name)
                            .accessibilityValue(preset.appearance.material.title)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(2)
                }
                .frame(height: CGFloat(min(6, (model.shelfPresets.count + 2) / 3)) * 44)
                .onAppear { reader.scrollTo(model.selectedShelfPresetID) }
            }
        }
        .padding(14).frame(width: 462)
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
            Text("新预设名称").font(.headline)
            TextField("名称", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameHasFocus)
                .onSubmit { if canSave { save(trimmed) } }
            if duplicate { Text("该名称已被使用").font(.caption).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                Button("保存") { save(trimmed) }.keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }
        .padding(14)
        .frame(width: 230)
        .onAppear { nameHasFocus = true }
    }

}
