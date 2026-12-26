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
    private enum Mode { case design, library, assistant }
    @State private var mode = Mode.design
    @State private var personal = false
    @State private var savingCopy = false
    @State private var choosingTemplate = false
    @State private var shelfColors = false
    @State private var previousDesign: IconRecipe?
    @State private var previousBrief: String?
    @State private var brief = ""
    @State private var notice: String?
    @State private var job: Task<Void, Never>?
    @State private var editOnPath: Bool?
    @State private var typedPath: Bool?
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
        if AppLanguage.current == .simplifiedChinese,
           let translated = Bundle.main.url(forResource: "SKILL.zh-Hans", withExtension: "md", subdirectory: "mbar-icon-studio") {
            return translated
        }
        return Bundle.main.url(forResource: "SKILL", withExtension: "md", subdirectory: "mbar-icon-studio")
    }
    private var validation: String? {
        do { try WorkshopArtwork.validate(draft, bundle: bundle, source: source); return nil }
        catch { return error.localizedDescription }
    }
    private var dirty: Bool { initial != draft || !brief.isEmpty }

    private var canGenerate: Bool {
        !brief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && brief.count <= 600 && job == nil
    }

    // Keep the preview and action row on screen. Only the editor scrolls.
    static func editorHeight(available: CGFloat, hasNotice: Bool) -> CGFloat {
        let fixedHeight: CGFloat = hasNotice ? 410 : 344
        return min(294, max(110, available - fixedHeight))
    }

    @ViewBuilder private func skillActions(_ skill: URL) -> some View {
        Button(L("library.copySkill")) {
            do { copy(try String(contentsOf: skill, encoding: .utf8), L("library.skillCopied")) }
            catch { notice = error.localizedDescription }
        }
        Button(L("studio.showSkillInFinder")) { NSWorkspace.shared.activateFileViewerSelecting([skill]) }
        Button(L("studio.copyMCPConfiguration")) {
            if let executable = Bundle.main.executableURL,
               let data = try? JSONSerialization.data(withJSONObject: ["mcpServers": ["mbar-icons": ["command": executable.path, "args": ["--icon-mcp"]]]], options: [.prettyPrinted, .withoutEscapingSlashes]) {
                copy(String(decoding: data, as: UTF8.self), L("studio.localMCPConfigurationCopiedItOffers"))
            }
        }
        Button(L("studio.browseExamples")) { NSWorkspace.shared.open(skill.deletingLastPathComponent().appendingPathComponent("examples")) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("studio.iconStudio")).font(.title2.bold())
                Text(name).lineLimit(1).foregroundStyle(.secondary)
                Spacer()
                if let previousDesign {
                    Button {
                        draft = previousDesign
                        previewOn = false
                        self.previousDesign = nil
                    } label: { Image(systemName: "arrow.uturn.backward") }
                    .accessibilityLabel(L("library.undo")).help(L("library.undo")).disabled(job != nil)
                }
                Button { savingCopy = true } label: {
                    Label(L("library.saveMenu"), systemImage: "square.and.arrow.down")
                }
                .disabled(validation != nil || job != nil)
                Menu(L("studio.recipe")) {
                    Button(L("studio.importJSON"), action: loadFile)
                    Button(L("studio.exportJSON"), action: export).disabled(validation != nil)
                    Button(L("studio.copyJSON")) { copy(draft.json, L("studio.iconRecipeCopied")) }.disabled(validation != nil)
                    if let skill {
                        Divider()
                        Menu(L("studio.loadExample")) {
                            ForEach(IconStudioServer.examples, id: \.self) { example in
                                Button(L("example." + example)) {
                                    readFile(skill.deletingLastPathComponent().appendingPathComponent("examples/" + example + ".json"))
                                }.disabled(example == "awake-cup" && bundle != IconRecipe.awakeBundle)
                            }
                        }
                        skillActions(skill)
                    }
                }.fixedSize().disabled(job != nil)
            }
            preview
            Picker(L("studio.editorMode"), selection: $mode) {
                Text(L("studio.designInteraction")).tag(Mode.design)
                Text(L("library.title")).tag(Mode.library)
                Text(L("studio.createWithAI")).tag(Mode.assistant)
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: .infinity)
            .disabled(job != nil)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch mode {
                    case .design: controls
                    case .library:
                        IconStudioGallery(library: model.workshopLibrary, bundle: bundle, source: source,
                                          draft: draft, isValid: validation == nil, personal: $personal, notice: $notice) {
                            do { try accept($0, mode: .library) }
                            catch { notice = error.localizedDescription }
                        }
                    case .assistant: assistant
                    }
                }.padding(14).frame(maxWidth: .infinity, alignment: .leading).settingsGroup().padding(2)
            }.id(mode)
                .frame(height: Self.editorHeight(available: NSScreen.main?.visibleFrame.height ?? 800,
                                                  hasNotice: notice != nil || validation != nil))
            if let message = notice ?? validation {
                Text(message).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            HStack {
                if model.iconRecipes[bundle] != nil {
                    Button(L("studio.restoreOriginal")) { confirmingRemoval = true }.disabled(job != nil)
                }
                Spacer()
                Button(L("common.cancel")) {
                    if dirty { confirmingDiscard = true } else { dismiss() }
                }.keyboardShortcut(.cancelAction)
                Button(L("studio.applyToShelf")) { save(draft) }.keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                    .disabled(validation != nil || job != nil)
            }
        }
        .padding(20).frame(width: AppLanguage.current == .english ? 656 : 620)
        .interactiveDismissDisabled(dirty || job != nil)
        .sheet(isPresented: $savingCopy) {
            IconStudioNameEditor(library: model.workshopLibrary, name: model.workshopLibrary.suggestedName(for: name)) { title in
                let saved = try model.workshopLibrary.save(draft, bundle: bundle, source: source, named: title)
                personal = true
                mode = .library
                notice = L("library.saved", saved.name)
            }
        }
        .onDisappear { job?.cancel() }
        .onChange(of: draft) { _, _ in notice = nil }
        .alert(L("studio.removeThisAppSStudioRecipe"), isPresented: $confirmingRemoval) {
            Button(L("studio.restoreOriginalDetail"), role: .destructive) { save(nil) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { Text(L("studio.thisRestoresThePreviousIconSource")) }
        .alert(L("studio.discard"), isPresented: $confirmingDiscard) {
            Button(L("icon.discard"), role: .destructive) { dismiss() }
            Button(L("icon.keepEditing"), role: .cancel) {}
        }
    }

    private var preview: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                sample(false)
                sample(true)
            }.onHover { hovering = $0 }
            HStack {
                Text(L("studio.preview")).font(.callout).foregroundStyle(.secondary)
                if draft.state != .still {
                    Picker(L("studio.simulatedState"), selection: $previewOn) {
                        Text(L("studio.off")).tag(false)
                        Text(L("studio.on")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                }
                Toggle(L("library.shelfColors"), isOn: $shelfColors).controlSize(.small)
                    .help(L("library.colorTip"))
                Spacer()
                Text(L("studio.hoverOrClickToPreviewWithout")).font(.caption).foregroundStyle(.secondary)
            }.frame(height: 20)
        }
    }

    private func sample(_ dark: Bool) -> some View {
        let on = draft.state == .still ? false : previewOn || (draft.state == .hover && hovering)
        var theme = shelfColors ? model.shelfAppearance : ShelfAppearance(material: .color, tint: .white, intensity: 0)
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
                                  style: shelfColors ? model.itemStyle(bundle) : .init(), preserveOriginal: model.iconLibrary.hasOverride(bundle))
                        .frame(width: CGFloat(size), height: CGFloat(size))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 82)
            .background(Color(white: dark ? 0.10 : 0.95), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(dark ? L("studio.toggleThePreviewOnADark") : L("studio.toggleThePreviewOnALight"))
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            Button(L("studio.original")) { previewDesign(.init()) }.disabled(source == nil)
            ForEach(IconStudioPreset.all(bundle: bundle).prefix(4)) { preset in
                Button(preset.title) { previewDesign(preset.recipe) }
            }
            Spacer()
            Button(L("library.browse")) { personal = false; mode = .library }
        }.controlSize(.small)
        Divider()
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
                Text(L("studio.weight"))
                Picker(L("studio.weight"), selection: $draft.weight) {
                    Text(L("studio.light")).tag(IconRecipe.Weight.light)
                    Text(L("studio.standard")).tag(IconRecipe.Weight.regular)
                    Text(L("studio.bold")).tag(IconRecipe.Weight.bold)
                }.labelsHidden().pickerStyle(.segmented)
            }
            GridRow {
                Text(L("studio.state"))
                Picker(L("studio.state"), selection: $draft.state) {
                    Text(L("studio.static")).tag(IconRecipe.State.still)
                    Text(L("studio.hover")).tag(IconRecipe.State.hover)
                    Text(L("studio.press")).tag(IconRecipe.State.press)
                    Text(L("studio.localToggle")).tag(IconRecipe.State.toggle)
                    if bundle == IconRecipe.awakeBundle {
                        Text(L("studio.sleepStatus")).tag(IconRecipe.State.keepAwake)
                    }
                }.labelsHidden().pickerStyle(.segmented)
                .onChange(of: draft.state) { _, value in
                    previewOn = false
                    if value == .still && draft.trigger == .active { draft.trigger = .hover }
                }
            }
            artRow(draft.state == .still ? L("studio.artwork") : L("studio.off"), value: $draft.off, tint: $draft.offColor)
            if draft.state != .still { artRow(L("studio.on"), active: true, value: $draft.on, tint: $draft.onColor) }
            GridRow {
                Text(L("studio.motion"))
                HStack {
                    Picker(L("studio.motion"), selection: $draft.motion) {
                        Text(L("studio.none")).tag(IconRecipe.Motion.none)
                        Text(L("studio.spin")).tag(IconRecipe.Motion.spin)
                        Text(L("studio.pulse")).tag(IconRecipe.Motion.pulse)
                        Text(L("studio.bounce")).tag(IconRecipe.Motion.bob)
                        Text(L("studio.swing")).tag(IconRecipe.Motion.swing)
                    }.frame(width: 104)
                    if draft.motion != .none {
                        Picker(L("studio.trigger"), selection: $draft.trigger) {
                            Text(L("studio.onHover")).tag(IconRecipe.Trigger.hover)
                            Text(L("studio.always")).tag(IconRecipe.Trigger.always)
                            if draft.state != .still { Text(L("studio.whenOn")).tag(IconRecipe.Trigger.active) }
                        }.frame(width: 120)
                        ShelfValueSlider(label: L("studio.animationPeriod"), range: 0.5...8, value: draft.seconds,
                                         keyboardStep: 0.1, unit: L("studio.s")) { draft.seconds = ($0 * 10).rounded() / 10 }
                            .frame(maxWidth: .infinity)
                        Text(L("studio.seconds", draft.seconds.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale)))).monospacedDigit().frame(width: 48)
                    }
                }.labelsHidden()
            }
        }
        if draft.state == .keepAwake {
            Text(L("studio.checksKeepingYouAwakeWhileTheShelfIs"))
                .font(.caption).foregroundStyle(.secondary)
        } else if draft.state == .toggle {
            Text(L("studio.localToggleTracksSuccessfulClicksIn"))
                .font(.caption).foregroundStyle(.secondary)
        } else {
            Text(L("studio.enterASymbolNameOrSource"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func artRow(_ label: String, active: Bool = false, value: Binding<String>, tint: Binding<String?>) -> some View {
        GridRow {
            Text(label)
            HStack {
                if value.wrappedValue.hasPrefix("draw:") {
                    Button { typedPath = active } label: {
                        Label(L("canvas.vector"), systemImage: "chevron.left.forwardslash.chevron.right")
                            .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
                    }
                    .help(L("studio.editVectorPath")).accessibilityLabel(L("studio.editVectorPath"))
                    .popover(isPresented: Binding(get: { typedPath == active }, set: { if !$0 { typedPath = nil } })) {
                        VectorPathEditor(text: value.wrappedValue) { path in
                            var updated = draft
                            if active { updated.on = path } else { updated.off = path }
                            previewDesign(updated)
                            previewOn = active
                            typedPath = nil
                        }
                    }
                } else {
                    TextField(L("studio.artworkLabel", label), text: value).textFieldStyle(.roundedBorder)
                        .font(.system(.callout, design: .monospaced))
                        .help(L("studio.enterASymbolNameSourceOr"))
                }
                Button { editOnPath = active } label: {
                    Label(L("canvas.draw"), systemImage: "pencil.and.outline")
                }.fixedSize().controlSize(.small).accessibilityLabel(L("canvas.edit", label))
                .sheet(isPresented: Binding(get: { editOnPath == active }, set: { if !$0 { editOnPath = nil } })) {
                    IconCanvas(recipe: draft, active: active, source: source) { updated in
                        previewDesign(updated)
                        previewOn = active
                    }
                }
                Menu(L("studio.choose")) {
                    Button(L("studio.savedOriginal")) { value.wrappedValue = "source" }.disabled(source == nil)
                    ForEach(["cup.and.saucer", "fanblades", "moon", "sun.max", "bolt", "bell", "heart", "star", "cloud", "power", "wifi", "display"], id: \.self) { symbol in
                        ForEach([symbol, symbol + ".fill"], id: \.self) { candidate in
                            if NSImage(systemSymbolName: candidate, accessibilityDescription: nil) != nil {
                                Button { value.wrappedValue = candidate } label: { Label(candidate, systemImage: candidate) }
                            }
                        }
                    }
                }.fixedSize().controlSize(.small)
                Toggle(L("studio.tint"), isOn: Binding(get: { tint.wrappedValue != nil }, set: { tint.wrappedValue = $0 ? "#168F86" : nil }))
                    .controlSize(.small)
                if tint.wrappedValue != nil {
                    ColorPicker(L("studio.colorLabel", label), selection: Binding(get: {
                        tint.wrappedValue.flatMap(ShelfTint.init(hex:))?.color ?? .teal
                    }, set: { tint.wrappedValue = ShelfTint(color: $0)?.hex }), supportsOpacity: false).labelsHidden()
                }
            }
        }
    }

    private var assistant: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("studio.describeTheIconYouWant")).font(.headline)
                if let previousBrief {
                    Button {
                        brief = previousBrief
                        self.previousBrief = nil
                    } label: { Image(systemName: "arrow.uturn.backward") }
                        .help(L("library.undoBrief")).accessibilityLabel(L("library.undoBrief"))
                }
                Spacer()
                Button { choosingTemplate = true } label: {
                    Label(L("library.templateMenu"), systemImage: "rectangle.and.pencil.and.ellipsis")
                }
                if let skill {
                    Menu(L("library.skillMenu")) { skillActions(skill) }.fixedSize()
                }
            }.disabled(job != nil).controlSize(.small)
            TextField(L("studio.tryAThinCoffeeCupThat"), text: $brief, axis: .vertical)
                .lineLimit(3...5).textFieldStyle(.roundedBorder).disabled(job != nil)
            if brief.count > 600 {
                Text(L("library.tooLong", brief.count)).font(.callout).foregroundStyle(.orange)
            }
            HStack {
                if job != nil {
                    ProgressView().controlSize(.small)
                    Button(L("studio.stop")) { job?.cancel(); job = nil; notice = nil }
                } else if IconDesignAssistant.available {
                    Button(L("studio.generateOnMac"), action: generate).disabled(!canGenerate)
                        .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                }
                Button(L("studio.matchKeywords")) {
                    do { try accept(draft.matching(brief, bundle: bundle)) }
                    catch { notice = error.localizedDescription }
                }.disabled(!canGenerate)
                .help(L("studio.matchShapesStatesAndMotionUsing"))
                Button(L("studio.copyPrompt")) { copy(prompt, L("studio.promptCopiedSendItToAn")) }
                    .disabled(job != nil || brief.count > 600)
                Button(L("studio.pasteAIRecipe")) {
                    guard let text = NSPasteboard.general.string(forType: .string) else { notice = L("studio.noTextOnTheClipboard"); return }
                    parse(text)
                }.disabled(job != nil)
            }
            Text(IconDesignAssistant.available ? L("studio.generateLocallyWithAppleIntelligenceOr") :
                    L("studio.onDeviceAIIsUnavailableMatch"))
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                ForEach([L("studio.coffeeCupFilledWhenOn"), L("studio.fanSlowSpinOnHover"),
                         source == nil ? L("library.moonSample") : L("studio.originalAlwaysPulse")], id: \.self) { sample in
                    Button(sample) { insertBrief(sample) }.controlSize(.small).disabled(job != nil)
                }
            }
            Text(L("studio.onlyTheBriefAndRecipeAre"))
                .font(.callout).foregroundStyle(.secondary)
        }
        .sheet(isPresented: $choosingTemplate) {
            IconStudioTemplateEditor(hasSource: source != nil, insert: insertBrief)
        }
    }

    private func insertBrief(_ text: String) {
        if text != brief { previousBrief = brief }
        brief = text
        notice = nil
    }

    private var prompt: String { draft.prompt(brief: brief, bundle: bundle, original: source != nil) }

    private func generate() {
        let request = prompt
        notice = L("studio.generatingOnThisMac")
        job = Task {
            do {
                let result = try await IconDesignAssistant.generate(request)
                try Task.checkCancellation()
                try accept(result)
            } catch {
                guard !Task.isCancelled else { return }
                notice = L("studio.generationFailed0YouCanStill", error.localizedDescription)
            }
            job = nil
        }
    }

    private func accept(_ value: IconRecipe, mode: Mode = .design) throws {
        try WorkshopArtwork.validate(value, bundle: bundle, source: source)
        previewDesign(value)
        self.mode = mode
    }
    private func previewDesign(_ value: IconRecipe) {
        if draft != value { previousDesign = draft }
        draft = value
        previewOn = false
        notice = nil
    }
    private func parse(_ text: String) {
        do { try accept(IconRecipe.parse(text, bundle: bundle)) }
        catch { notice = error.localizedDescription }
    }
    private func copy(_ text: String, _ message: String) {
        let board = NSPasteboard.general
        board.clearContents()
        notice = board.setString(text, forType: .string) ? message : L("studio.couldNotCopyToTheClipboard")
    }
    private func loadFile() {
        let panel = NSOpenPanel()
        panel.title = L("file.openRecipe")
        panel.prompt = L("file.import")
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
                throw IconRecipe.Invalid(L("studio.chooseAUTF8JSONFile"))
            }
            parse(text)
        } catch { notice = error.localizedDescription }
    }
    private func export() {
        let panel = NSSavePanel()
        panel.title = L("file.exportRecipe")
        panel.prompt = L("file.export")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MBAR-icon.json"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do { try draft.json.write(to: file, atomically: true, encoding: .utf8); notice = L("studio.recipeExported") }
        catch { notice = error.localizedDescription }
    }
    private func save(_ value: IconRecipe?) {
        do { try model.saveRecipe(value, bundle: bundle); dismiss() }
        catch { notice = error.localizedDescription }
    }
}

struct VectorPathEditor: View {
    @State var text: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("studio.vectorPath2424")).font(.headline)
            TextEditor(text: $text).font(.system(.body, design: .monospaced)).frame(height: 126)
            Text(L("studio.separateLayersWithAndUseStroke")).font(.caption)
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("studio.updatePreview")) { save(text) }
                    .disabled((try? IconRecipe.paths(text)) == nil)
            }
        }.padding(14).frame(width: 434)
    }
}
