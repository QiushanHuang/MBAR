import AppKit
import MBARCore
import SwiftUI
import UniformTypeIdentifiers

struct IconWorkshop: View {
    @ObservedObject var model: AppModel
    let bundle: String
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var draft: IconRecipe
    @State private var previewOn = false
    @State private var hovering = false
    @State private var ai = false
    @State private var brief = ""
    @State private var notice: String?
    @State private var job: Task<Void, Never>?
    @State private var editOnPath: Bool?
    @State private var confirmingRemoval = false
    @State private var confirmingDiscard = false
    private let initial: IconRecipe

    init(model: AppModel, bundle: String, name: String) {
        self.model = model
        self.bundle = bundle
        self.name = name
        let fallback = model.iconLibrary.entry(bundle).image == nil
            ? IconRecipe(off: "star", on: "star.fill", state: .hover) : IconRecipe()
        let value = model.iconRecipes[bundle] ?? (bundle == IconRecipe.awakeBundle ? .coffee(bundle: bundle) : fallback)
        initial = value
        _draft = State(initialValue: value)
    }

    private var source: NSImage? { model.iconLibrary.entry(bundle).image }
    private var skill: URL? {
        Bundle.main.url(forResource: "SKILL", withExtension: "md", subdirectory: "mbar-icon-studio")
    }
    private var validation: String? {
        do { try WorkshopArtwork.validate(draft, bundle: bundle, source: source); return nil }
        catch { return error.localizedDescription }
    }
    private var dirty: Bool { initial != draft || !brief.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("图标工坊").font(.title2.bold())
                Text(name).lineLimit(1).foregroundStyle(.secondary)
                Spacer()
                Menu("方案") {
                    Button("导入 JSON…", action: loadFile)
                    Button("导出 JSON…", action: export).disabled(validation != nil)
                    Button("复制 JSON") { copy(draft.json, "已复制图标方案") }.disabled(validation != nil)
                    if let skill {
                        Divider()
                        Menu("载入示例") {
                            ForEach(IconStudioServer.examples, id: \.self) { example in
                                Button(example) {
                                    readFile(skill.deletingLastPathComponent().appendingPathComponent("examples/" + example + ".json"))
                                }.disabled(example == "awake-cup" && bundle != IconRecipe.awakeBundle)
                            }
                        }
                        Button("在访达中显示 Skill") { NSWorkspace.shared.activateFileViewerSelecting([skill]) }
                        Button("复制 MCP 配置") {
                            if let executable = Bundle.main.executableURL,
                               let data = try? JSONSerialization.data(withJSONObject: ["mcpServers": ["mbar-icons": ["command": executable.path, "args": ["--icon-mcp"]]]], options: [.prettyPrinted, .withoutEscapingSlashes]) {
                                copy(String(decoding: data, as: UTF8.self), "已复制本地 MCP 配置。仅提供示例、提示词和预览，不会自动应用。")
                            }
                        }
                        Button("浏览示例方案") { NSWorkspace.shared.open(skill.deletingLastPathComponent().appendingPathComponent("examples")) }
                    }
                }.fixedSize().disabled(job != nil)
            }
            preview
            Picker("工作方式", selection: $ai) {
                Text("图形与交互").tag(false)
                Text("AI 创作").tag(true)
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: .infinity)
            .disabled(job != nil)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if ai { assistant } else { controls }
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).settingsGroup().padding(2)
            }.frame(height: 294)
            if let message = notice ?? validation {
                Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            HStack {
                if model.iconRecipes[bundle] != nil {
                    Button("恢复原图标…") { confirmingRemoval = true }.disabled(job != nil)
                }
                Spacer()
                Button("取消") {
                    if dirty { confirmingDiscard = true } else { dismiss() }
                }.keyboardShortcut(.cancelAction)
                Button("应用到下拉栏") { save(draft) }.keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                    .disabled(validation != nil || job != nil)
            }
        }
        .padding(20).frame(width: 620)
        .interactiveDismissDisabled(dirty || job != nil)
        .onDisappear { job?.cancel() }
        .onChange(of: draft) { _, _ in notice = nil }
        .alert("移除这个应用的工坊方案？", isPresented: $confirmingRemoval) {
            Button("恢复原图标", role: .destructive) { save(nil) }
            Button("取消", role: .cancel) {}
        } message: { Text("会恢复之前的图标来源。想留存当前方案，可先从“方案”菜单导出。") }
        .alert("放弃本次编辑？", isPresented: $confirmingDiscard) {
            Button("放弃", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var preview: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                sample(false)
                sample(true)
            }.onHover { hovering = $0 }
            HStack {
                Text("预览").font(.callout).foregroundStyle(.secondary)
                if draft.state != .still {
                    Picker("模拟状态", selection: $previewOn) {
                        Text("关闭").tag(false)
                        Text("开启").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                }
                Spacer()
                Text("移入或点按试用，预览不会操作应用").font(.caption).foregroundStyle(.secondary)
            }.frame(height: 20)
        }
    }

    private func sample(_ dark: Bool) -> some View {
        let on = draft.state == .still ? false : previewOn || (draft.state == .hover && hovering)
        var theme = model.shelfAppearance
        theme.material = .color
        theme.tint = dark ? .black : .white
        theme.opacity = 1
        theme.gradient = .none
        return Button {
            if draft.state != .still { previewOn.toggle() }
        } label: {
            HStack(spacing: 24) {
                ForEach([18, 42], id: \.self) { size in
                    WorkshopGlyph(recipe: draft, active: on, hovered: hovering, source: source, appearance: theme,
                                  style: model.itemStyle(bundle), preserveOriginal: model.iconLibrary.hasOverride(bundle))
                        .frame(width: CGFloat(size), height: CGFloat(size))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(Color(white: dark ? 0.10 : 0.95), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(dark ? "深色预览，切换模拟状态" : "浅色预览，切换模拟状态")
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            Button("沿用原图") { draft = .init() }.disabled(source == nil)
            Button("咖啡杯") { draft = .coffee(bundle: bundle) }
            Button("风扇") { draft = .init(off: "fanblades", on: "fanblades.fill", state: .hover, motion: .spin) }
            Button("月亮") { draft = .init(off: "moon", on: "moon.stars.fill", state: .press, motion: .swing, trigger: .active) }
            Button("心跳") { draft = .init(off: "heart", on: "heart.fill", onColor: "#F04D68", state: .toggle, motion: .pulse, trigger: .active) }
        }.controlSize(.small)
        Divider()
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
                Text("线条")
                Picker("线条", selection: $draft.weight) {
                    Text("轻盈").tag(IconRecipe.Weight.light)
                    Text("标准").tag(IconRecipe.Weight.regular)
                    Text("粗体").tag(IconRecipe.Weight.bold)
                }.labelsHidden().pickerStyle(.segmented)
            }
            GridRow {
                Text("状态")
                Picker("状态", selection: $draft.state) {
                    Text("固定").tag(IconRecipe.State.still)
                    Text("悬停").tag(IconRecipe.State.hover)
                    Text("按下").tag(IconRecipe.State.press)
                    Text("本地切换").tag(IconRecipe.State.toggle)
                    if bundle == IconRecipe.awakeBundle {
                        Text("跟随防休眠").tag(IconRecipe.State.keepAwake)
                    }
                }.labelsHidden().pickerStyle(.segmented)
                .onChange(of: draft.state) { _, value in
                    previewOn = false
                    if value == .still && draft.trigger == .active { draft.trigger = .hover }
                }
            }
            artRow(draft.state == .still ? "图形" : "关闭", value: $draft.off, tint: $draft.offColor)
            if draft.state != .still { artRow("开启", value: $draft.on, tint: $draft.onColor) }
            GridRow {
                Text("动效")
                HStack {
                    Picker("动效", selection: $draft.motion) {
                        Text("无").tag(IconRecipe.Motion.none)
                        Text("旋转").tag(IconRecipe.Motion.spin)
                        Text("呼吸").tag(IconRecipe.Motion.pulse)
                        Text("轻跳").tag(IconRecipe.Motion.bob)
                        Text("摇摆").tag(IconRecipe.Motion.swing)
                    }.frame(width: 104)
                    if draft.motion != .none {
                        Picker("触发", selection: $draft.trigger) {
                            Text("悬停时").tag(IconRecipe.Trigger.hover)
                            Text("一直播放").tag(IconRecipe.Trigger.always)
                            if draft.state != .still { Text("开启时").tag(IconRecipe.Trigger.active) }
                        }.frame(width: 120)
                        ShelfValueSlider(label: "动效周期", range: 0.5...8, value: draft.seconds,
                                         keyboardStep: 0.1, unit: "秒") { draft.seconds = ($0 * 10).rounded() / 10 }
                            .frame(maxWidth: .infinity)
                        Text("\(draft.seconds, specifier: "%.1f") 秒").monospacedDigit().frame(width: 48)
                    }
                }.labelsHidden()
            }
        }
        if draft.state == .keepAwake {
            Text("只在下拉栏展开时读取 KeepingYouAwake 的状态。无法确认时显示问号。")
                .font(.caption).foregroundStyle(.secondary)
        } else if draft.state == .toggle {
            Text("本地切换只记录本次运行中成功转发的左键操作，不代表应用实际状态。")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            Text("输入系统符号名或 source 沿用原图。自选颜色优先于全局配色。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func artRow(_ label: String, value: Binding<String>, tint: Binding<String?>) -> some View {
        GridRow {
            Text(label)
            HStack {
                if value.wrappedValue.hasPrefix("draw:") {
                    let isOn = label == "开启"
                    Button { editOnPath = isOn } label: {
                        Label("自绘矢量 · 编辑路径…", systemImage: "pencil.and.outline")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .popover(isPresented: Binding(get: { editOnPath == isOn }, set: { if !$0 { editOnPath = nil } })) {
                        VectorPathEditor(text: value.wrappedValue, save: { value.wrappedValue = $0; editOnPath = nil })
                    }
                } else {
                    TextField(label + "图形", text: value).textFieldStyle(.roundedBorder)
                        .font(.system(.callout, design: .monospaced))
                        .help("系统符号名、source 或 draw: 矢量路径")
                }
                Menu("选择") {
                    Button("已保存的原图") { value.wrappedValue = "source" }.disabled(source == nil)
                    ForEach(["cup.and.saucer", "fanblades", "moon", "sun.max", "bolt", "bell", "heart", "star", "cloud", "power", "wifi", "display"], id: \.self) { symbol in
                        ForEach([symbol, symbol + ".fill"], id: \.self) { candidate in
                            if NSImage(systemSymbolName: candidate, accessibilityDescription: nil) != nil {
                                Button { value.wrappedValue = candidate } label: { Label(candidate, systemImage: candidate) }
                            }
                        }
                    }
                }.fixedSize().controlSize(.small)
                Toggle("着色", isOn: Binding(get: { tint.wrappedValue != nil }, set: { tint.wrappedValue = $0 ? "#168F86" : nil }))
                    .controlSize(.small)
                if tint.wrappedValue != nil {
                    ColorPicker(label + "颜色", selection: Binding(get: {
                        tint.wrappedValue.flatMap(ShelfTint.init(hex:))?.color ?? .teal
                    }, set: { tint.wrappedValue = ShelfTint(color: $0)?.hex }), supportsOpacity: false).labelsHidden()
                }
            }
        }
    }

    private var assistant: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("想做一个什么样的图标？").font(.headline)
            TextField("例如：细线咖啡杯，开启后填充黑色，鼠标移入时轻跳", text: $brief, axis: .vertical)
                .lineLimit(3...5).textFieldStyle(.roundedBorder).disabled(job != nil)
            HStack {
                if job != nil {
                    ProgressView().controlSize(.small)
                    Button("停止生成") { job?.cancel(); job = nil }
                } else if IconDesignAssistant.available {
                    Button("本机 AI 生成", action: generate).disabled(brief.isEmpty)
                        .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                }
                Button("本地匹配") {
                    do { try accept(draft.matching(brief, bundle: bundle)) }
                    catch { notice = error.localizedDescription }
                }.disabled(job != nil || brief.isEmpty)
                .help("根据内置关键词匹配图形、状态和动效，不调用 AI。")
                Button("复制提示词") { copy(prompt, "已复制。将提示词交给 AI，再把返回的 JSON 粘贴到这里。") }
                    .disabled(job != nil)
                Button("粘贴 AI 方案") {
                    guard let text = NSPasteboard.general.string(forType: .string) else { notice = "剪贴板里没有文本。"; return }
                    parse(text)
                }.disabled(job != nil)
            }
            Text(IconDesignAssistant.available ? "本机生成使用 Apple 智能。也可复制提示词交给其他 AI。" :
                    "本机 AI 暂不可用。可用关键词本地匹配，或把提示词交给 Codex，再粘贴返回的 JSON。")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                ForEach(["咖啡杯，开启时填充", "风扇悬停慢速旋转", "原图持续呼吸"], id: \.self) { sample in
                    Button(sample) { brief = sample }.controlSize(.small).disabled(job != nil)
                }
            }
            Text("只复制描述和当前方案，不会自动附加图片或路径。先预览，再应用。")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var prompt: String { draft.prompt(brief: brief, bundle: bundle, original: source != nil) }

    private func generate() {
        let request = prompt
        notice = "正在本机生成…"
        job = Task {
            do {
                let result = try await IconDesignAssistant.generate(request)
                try Task.checkCancellation()
                try accept(result)
            } catch {
                guard !Task.isCancelled else { return }
                notice = "生成未完成。\(error.localizedDescription) 可改用复制提示词。"
            }
            job = nil
        }
    }

    private func accept(_ value: IconRecipe) throws {
        try WorkshopArtwork.validate(value, bundle: bundle, source: source)
        draft = value
        previewOn = false
        ai = false
        notice = nil
    }
    private func parse(_ text: String) {
        do { try accept(IconRecipe.parse(text, bundle: bundle)) }
        catch { notice = error.localizedDescription }
    }
    private func copy(_ text: String, _ message: String) {
        let board = NSPasteboard.general
        board.clearContents()
        notice = board.setString(text, forType: .string) ? message : "写入剪贴板失败。"
    }
    private func loadFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let file = panel.url else { return }
        readFile(file)
    }
    private func readFile(_ file: URL) {
        do {
            let reader = try FileHandle(forReadingFrom: file)
            defer { try? reader.close() }
            let data = try reader.read(upToCount: 16385) ?? Data()
            guard data.count <= 16384, let text = String(data: data, encoding: .utf8) else {
                throw IconRecipe.Invalid("请选择不超过 16 KB 的 UTF-8 JSON。")
            }
            parse(text)
        } catch { notice = error.localizedDescription }
    }
    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MBAR-icon.json"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do { try draft.json.write(to: file, atomically: true, encoding: .utf8); notice = "方案已导出" }
        catch { notice = error.localizedDescription }
    }
    private func save(_ value: IconRecipe?) {
        do { try model.saveRecipe(value, bundle: bundle); dismiss() }
        catch { notice = error.localizedDescription }
    }
}

private struct VectorPathEditor: View {
    @State var text: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("矢量路径 · 24 × 24").font(.headline)
            TextEditor(text: $text).font(.system(.body, design: .monospaced)).frame(height: 126)
            Text("用 | 分层，支持 stroke、fill 和 M L Q C Z 绝对坐标。").font(.caption)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("更新预览") { save(text) }
                    .disabled((try? IconRecipe.paths(text)) == nil)
            }
        }.padding(14).frame(width: 434)
    }
}
