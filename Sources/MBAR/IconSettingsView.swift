import SwiftUI
import UniformTypeIdentifiers
import MBARCore

struct IconSettingsView: View {
    @ObservedObject var library: IconLibrary
    let bundle: String
    let name: String
    let dismiss: () -> Void
    var shelfAppearance: ShelfAppearance?
    var globalScale: Double = 1
    var model: AppModel?
    @State private var workshopOpen = false
    @State private var previewOn = false
    var itemStyle: Binding<ShelfItemStyle>?
    @State private var editingStyle = false
    @State private var readTask: Task<Void, Never>?
    @State private var readStage: NativeReadStage?
    @State private var selected: IconCandidate?
    @State private var imported: IconDecodedImage?
    @State private var native: NativeIconPreview?
    @State private var mode: IconDisplayMode = .original
    @State private var working = false
    @State private var message: String?
    @State private var restartProblem: String?
    @State private var confirmsReset = false
    @State private var confirmsDismiss = false
    @State private var confirmsUndo = false
    @StateObject var captureGuide = CaptureGuideSession()
    var relauncher: AppRelauncher? = AppRelauncher.available ? .shared : nil
    @State private var resetDetails = ""
    private var protectsEdits: Bool {
        hasDraft || workshopOpen || editingStyle || confirmsReset || confirmsDismiss || confirmsUndo
            || (working && readTask == nil)
    }
    private var needsReveal: Bool { model?.shouldRevealForCapture(bundle) == true }
    private var entry: IconEntry { library.entry(bundle) }
    private var hasDraft: Bool { selected != nil || imported != nil || native != nil }
    // Editing the underlying source still needs an unmodified preview, even
    // when the active Studio design replaces that source completely.
    private var recipe: IconRecipe? { hasDraft ? nil : model?.iconRecipes[bundle] }
    private var preview: NSImage? {
        if let native { return IconLibrary.image(native.prepared.image.png, mode: mode, pointSize: native.prepared.pointSize) }
        if let imported { return IconLibrary.image(imported.png, mode: mode, pointSize: imported.resourcePointSize) }
        if let selected { return IconLibrary.image(selected.image.png, mode: mode, pointSize: selected.image.resourcePointSize) }
        return entry.image
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(L("icon.iconFor0", name)).font(.title2.bold()).lineLimit(1)
                Spacer()
                if let model {
                    Button { workshopOpen = true } label: {
                        Label(model.iconRecipes[bundle] == nil ? L("icon.iconStudio") : L("icon.editRecipe"), systemImage: "wand.and.stars")
                    }
                    .help(hasDraft ? L("icon.saveOrDiscardYourIconChoice") : L("icon.designIconStatesAndMotionOr"))
                    .disabled(working || hasDraft || entry.state == .multiple)
                    .sheet(isPresented: $workshopOpen) {
                        IconWorkshop(model: model, bundle: bundle, name: name)
                    }
                }
                Button(L("common.close"), action: requestDismiss).keyboardShortcut(.cancelAction).disabled(working)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(native != nil ? L("read.preview") : hasDraft ? L("icon.previewUnsaved") : L("icon.currentIcon"))
                        .font(.headline)
                    InfoButton(label: L("icon.aboutThePreviews"),
                               detail: recipe == nil ? L("icon.theFirstTwoPreviewsShowThe") : L("icon.recipePreview"))
                    if let recipe, recipe.state != .still {
                        Picker(L("studio.simulatedState"), selection: $previewOn) {
                            Text(L("studio.off")).tag(false)
                            Text(L("studio.on")).tag(true)
                        }.pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
                    }
                }
                HStack(spacing: 10) {
                    let image = preview
                    sample(image, dark: false)
                    sample(image, dark: true)
                    if let appearance = shelfAppearance, let itemStyle {
                        VStack(spacing: 5) {
                            let resolved = itemStyle.wrappedValue.resolving(appearance)
                            let size = ShelfMetrics.glyphSize(recipe == nil ? image?.size : nil, scale: itemStyle.wrappedValue.scale ?? globalScale)
                            Group {
                                if let recipe {
                                    WorkshopGlyph(recipe: recipe, active: recipe.state != .still && previewOn, hovered: false,
                                                  source: image, appearance: appearance, style: itemStyle.wrappedValue,
                                                  preserveOriginal: library.hasOverride(bundle))
                                } else {
                                    ShelfItemGlyph(image: image, appearance: appearance, style: itemStyle.wrappedValue,
                                                   preserveOriginal: hasDraft || library.hasOverride(bundle))
                                }
                            }
                                .frame(width: min(112, size.width), height: min(38, size.height))
                                .frame(width: 112, height: 38)
                                .background(sampleBase(resolved), in: RoundedRectangle(cornerRadius: 7))
                            Text(itemStyle.wrappedValue.isInherited ? L("icon.shelfColor") : L("icon.customized")).font(.caption).foregroundStyle(.secondary)
                        }.help(L("icon.simulatedShelfColorTheResultDepends"))
                        Spacer()
                        Button(L("icon.customize")) { editingStyle = true }
                            .disabled(working)
                            .accessibilityLabel(L("icon.customizeTheColorSizeAndOpacity"))
                            .popover(isPresented: $editingStyle, arrowEdge: .bottom) {
                                ShelfItemStyleEditor(name: name, image: image, appearance: appearance,
                                    globalScale: globalScale, preserveOriginal: hasDraft || library.hasOverride(bundle),
                                    draft: itemStyle.wrappedValue, cancel: { editingStyle = false }, save: { style in
                                        itemStyle.wrappedValue = style
                                        editingStyle = false
                                    })
                            }
                    }
                }
                if hasDraft {
                    HStack {
                        Text(L("icon.rendering"))
                        Picker(L("icon.rendering"), selection: $mode) {
                            Text(L("icon.originalColors")).tag(IconDisplayMode.original)
                            Text(L("icon.shelfColorDetail")).tag(IconDisplayMode.template)
                        }.labelsHidden().pickerStyle(.segmented).frame(width: 280)
                    }
                }
            }

            if model?.iconRecipes[bundle] != nil {
                Label(L("icon.aStudioRecipeIsActiveChanging"), systemImage: "wand.and.stars")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text(L("icon.availableIcons")).font(.headline)
                Spacer()
                if entry.scanning {
                    ProgressView().controlSize(.small)
                    Button(L("icon.cancelScan")) { library.stopScan(bundle) }.disabled(working)
                } else {
                    Button { library.scanCandidates(bundle, force: true) } label: {
                        Label(L("icon.rescan"), systemImage: "arrow.clockwise")
                    }.disabled(working)
                }
            }
            HStack(spacing: 8) {
                Button(L("icon.importImage"), action: importFile).disabled(working || entry.state == .multiple)
                Button(action: captureNative) {
                    Label(needsReveal ? L("icon.revealAndCapture") : L("icon.captureNativeIcon"), systemImage: "camera.viewfinder")
                }
                .disabled(working || !library.canCaptureNative(bundle))
                InfoButton(label: L("icon.aboutNativeCapture"), detail: needsReveal
                    ? L("icon.onlyThisAppAppearsTemporarilyHiding") : L("icon.captureTheVisibleMenuBarIcon"))
                if readTask != nil {
                    Button(L("icon.cancelCapture")) { readTask?.cancel() }
                        .keyboardShortcut(.cancelAction)
                }
                Spacer()
            }
            if entry.candidates.isEmpty {
                Text(emptyCandidateMessage)
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .padding(10).settingsGroup()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                        ForEach(entry.candidates) { candidate in
                            candidateButton(candidate)
                        }
                    }.padding(2)
                }.frame(height: captureGuide.required ? 86 : 180)
            }
            if !entry.message.isEmpty { Text(entry.message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if captureGuide.required {
                VStack(alignment: .leading, spacing: 8) {
                    if let target = PermissionTarget.current {
                        PermissionFileCard(pane: .screenCapture, target: target, compact: true)
                    } else {
                        Text(L("icon.allowMBARToCaptureMenuBar")).font(.subheadline.bold())
                    }
                    Text(L("icon.allowScreenRecordingInSystemSettings"))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button(L("recording.showGuide"), action: captureGuide.reopen)
                        Button(L("icon.retryCapture"), action: captureNative).disabled(working)
                        if let relauncher {
                            Button(L("icon.restartMBAR")) {
                                restartProblem = nil
                                relauncher.restart(iconBundle: bundle) { restartProblem = $0 }
                            }.disabled(working || protectsEdits)
                        }
                    }
                    if hasDraft {
                        Text(L("restart.saveFirst")).font(.caption).foregroundStyle(.secondary)
                    } else if let restartProblem {
                        Text(restartProblem).font(.caption).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(10).settingsGroup()
            }
            if !captureGuide.required, let error = message ?? library.storageError {
                Text(error).font(.caption).foregroundStyle(error == L("common.saved") ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if selected != nil || (!hasDraft && (!entry.source.isEmpty || entry.mapping != nil)) {
                DisclosureGroup(L("icon.sourceDetails")) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(selected?.locator.label ?? entry.source).textSelection(.enabled)
                        if !hasDraft, let mapping = entry.mapping {
                            Text(L("icon.appVersionAtSelection01", mapping.identity.shortVersion, mapping.identity.version))
                            Text(L("icon.date", mapping.origin == .nativeSnapshot ? L("icon.capturedAt") : L("icon.selectedAt"), mapping.selectedAt.formatted(Date.FormatStyle().locale(AppLanguage.locale))))
                        }
                        if !hasDraft, entry.mapping?.origin == .automatic {
                            Text(L("icon.automaticMatchingUsesTheNameAnd"))
                        }
                    }.font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Divider()
            HStack {
                if library.hasOverride(bundle) || library.canUndo(bundle) {
                    Menu(L("icon.moreActions")) {
                        if library.hasOverride(bundle) {
                            Button(L("icon.restoreAutomaticMatching")) {
                                working = true
                                Task { @MainActor in
                                    resetDetails = await library.fallbackDescription(bundle)
                                    working = false; confirmsReset = true
                                }
                            }
                        }
                        if library.canUndo(bundle) {
                            Button(L("icon.undoLastChange")) {
                                if hasDraft { confirmsUndo = true }
                                else { perform { try library.undo(bundle) } }
                            }
                        }
                    }.disabled(working)
                }
                Spacer()
                if let readStage {
                    Text(readStage.title).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                } else if native != nil, message == nil {
                    Label(L("read.ready"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.mbarAccent).font(.callout)
                }
                if working { ProgressView().controlSize(.small) }
                Button(native != nil ? L("icon.useSnapshot") : (imported == nil ? L("icon.useThisIcon") : L("icon.useCustomImage")), action: save)
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                    .disabled(working || !hasDraft || library.storageError != nil)
            }
        }.padding(22).frame(width: AppLanguage.current == .english ? 660 : 600)
            .interactiveDismissDisabled(hasDraft || working)
            .background(CaptureSheetTermination(protectsEdits: protectsEdits).frame(width: 0, height: 0))
            .onAppear { library.scanCandidates(bundle) }
            .onDisappear {
                readTask?.cancel()
                captureGuide.finish()
            }
            .alert(L("icon.restoreAutomaticMatchingDetail"), isPresented: $confirmsReset) {
                Button(L("common.cancel"), role: .cancel) {}
                Button(L("icon.restore")) { perform { try library.reset(bundle) } }
            } message: {
                Text(resetDetails + L("icon.resetWarning") + (hasDraft ? L("icon.yourUnsavedSelectionWillAlsoBe") : ""))
            }
            .alert(L("icon.discardTheUnsavedIcon"), isPresented: $confirmsDismiss) {
                Button(L("icon.keepEditing"), role: .cancel) {}
                Button(L("icon.discard"), role: .destructive, action: dismiss)
            } message: {
                Text(L("icon.closingNowWillDiscardTheCurrent"))
            }
            .alert(L("icon.undoTheLastChange"), isPresented: $confirmsUndo) {
                Button(L("common.cancel"), role: .cancel) {}
                Button(L("icon.undo")) { perform { try library.undo(bundle) } }
            } message: {
                Text(L("icon.thisUndoesTheLastSavedChange"))
            }
    }
    private func requestDismiss() {
        if hasDraft { confirmsDismiss = true } else { dismiss() }
    }
    private func candidateButton(_ candidate: IconCandidate) -> some View {
        let chosen = selected?.id == candidate.id
        return Button {
            selected = candidate; imported = nil; native = nil; mode = candidate.suggestedMode; message = nil
        } label: {
            VStack(spacing: 8) {
                if let image = IconLibrary.image(candidate.image.png, mode: candidate.suggestedMode, pointSize: candidate.image.resourcePointSize) {
                    Image(nsImage: image).resizable().scaledToFit().frame(width: 36, height: 28)
                }
                Text(URL(fileURLWithPath: candidate.evidence.path).lastPathComponent)
                    .font(.caption).lineLimit(2).frame(height: 30)
            }.frame(maxWidth: .infinity, minHeight: 84).padding(10)
                .background(chosen ? Color.teal.opacity(0.13) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(chosen ? Color.teal : .clear, lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 4) {
                        if candidate.evidence.ambiguousVariant {
                            Image(systemName: "exclamationmark.circle").foregroundStyle(.secondary)
                        }
                        if chosen {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mbarAccent)
                        }
                    }.padding(7)
                }
        }.buttonStyle(.plain)
            .help(candidate.locator.label + (candidate.evidence.ambiguousVariant ? L("icon.confirmVariant") : ""))
            .accessibilityLabel(L("icon.chooseIcon01", candidate.evidence.path, candidate.evidence.ambiguousVariant ? L("icon.variantHint") : ""))
            .accessibilityValue(chosen ? L("icon.selected") : L("icon.notSelected"))
            .disabled(working)
    }

    private var emptyCandidateMessage: String {
        if entry.scanning { return L("icon.searchingForIcons") }
        if entry.state == .multiple { return L("icon.individualIconMatchingIsUnavailableFor") }
        if entry.image != nil { return L("icon.noOtherIconsFound") }
        return library.canCaptureNative(bundle)
            ? L("icon.noMatchingIconsFoundImportAn")
            : L("icon.noMatchingIconsFoundImportAnDetail")
    }
    private func sampleBase(_ appearance: ShelfAppearance) -> Color {
        if appearance.material == .color { return appearance.tint.color }
        if appearance.iconTreatment == .lightInk { return Color(white: 0.12) }
        if appearance.iconTreatment == .darkInk { return Color(white: 0.94) }
        return Color(nsColor: .controlBackgroundColor)
    }
    private func sample(_ preview: NSImage?, dark: Bool) -> some View {
        HStack(spacing: 16) {
            if let recipe {
                let theme = ShelfAppearance(material: .color, tint: dark ? .black : .white, intensity: 0, opacity: 1)
                ForEach([18, 42], id: \.self) { size in
                    WorkshopGlyph(recipe: recipe, active: recipe.state != .still && previewOn, hovered: false,
                                  source: preview, appearance: theme, style: .init(), preserveOriginal: library.hasOverride(bundle))
                        .frame(width: CGFloat(size), height: CGFloat(size))
                        .frame(width: size == 18 ? 30 : 48, height: 44)
                }
            } else if let preview {
                Image(nsImage: preview).resizable().interpolation(.high).scaledToFit()
                    .frame(width: min(30, preview.size.width), height: min(28, preview.size.height))
                    .frame(width: 30, height: 28)
                Image(nsImage: preview).resizable().interpolation(.high).scaledToFit().frame(width: 48, height: 44)
            } else { Image(systemName: "circle.dotted").frame(width: 94, height: 44) }
        }.foregroundStyle(dark ? .white : .black).padding(10)
            .background(dark ? Color(white: 0.14) : Color(white: 0.94), in: RoundedRectangle(cornerRadius: 9))
            .environment(\.colorScheme, dark ? .dark : .light)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(dark ? L("icon.darkBackgroundPreview") : L("icon.lightBackgroundPreview"))
    }
    private func importFile() {
        let panel = NSOpenPanel()
        panel.title = L("file.importIcon")
        panel.prompt = L("file.import")
        panel.allowedContentTypes = [.png, .tiff, .jpeg]; panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            working = true; message = nil
            Task { @MainActor in
                defer { working = false }
                do { imported = try await library.importImage(url); selected = nil; native = nil; mode = .original }
                catch { message = error.localizedDescription }
            }
        }
    }
    private func captureNative() {
        guard !working, readTask == nil else { return }
        working = true
        message = nil
        restartProblem = nil
        readStage = .checking
        readTask = Task { @MainActor in
            defer { working = false; readTask = nil; readStage = nil }
            do {
                let result: NativeIconPreview
                if let model {
                    result = try await model.readNativePreview(bundle) { stage in readStage = stage }
                } else {
                    result = try await library.nativePreview(bundle)
                }
                try Task.checkCancellation()
                native = result; selected = nil; imported = nil; mode = result.prepared.mode
                captureGuide.finish()
            } catch is CancellationError { message = L("icon.captureCanceled") }
            catch {
                guard !Task.isCancelled else { return }
                message = captureGuide.report(error) ? nil : error.localizedDescription
            }
        }
    }
    private func save() {
        working = true; message = nil
        Task { @MainActor in
            defer { working = false }
            do {
                if let native { try library.saveNative(native, mode: mode, bundle: bundle) }
                else if let imported { try library.saveImport(imported, mode: mode, bundle: bundle) }
                else if let selected { try await library.choose(selected, mode: mode, bundle: bundle) }
                selected = nil; imported = nil; native = nil; message = L("common.saved")
            } catch { message = error.localizedDescription }
        }
    }
    private func perform(_ operation: () throws -> Void) {
        do { try operation(); selected = nil; imported = nil; native = nil; message = nil }
        catch { message = error.localizedDescription }
    }
}
