import AppKit
import MBARCore
import SwiftUI

struct IconCanvas: View {
    let original: IconRecipe
    let active: Bool
    let source: NSImage?
    let save: (IconRecipe) -> Void
    @State private var drawing: IconDrawing
    @State private var layer: IconDrawing.Layer
    @State private var tool: IconDrawing.Tool
    @State private var points: [CGPoint] = []
    @State private var filled = false
    @State private var stampSize: CGFloat = 8
    @State private var editingPath = false
    @State private var message: String?
    @GestureState private var tracking = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    init(recipe: IconRecipe, active: Bool, source: NSImage?, save: @escaping (IconRecipe) -> Void) {
        original = recipe
        self.active = active
        self.source = source
        self.save = save
        let editor = IconDrawing(recipe: recipe, active: active)
        let decorate = !editor.artwork.hasPrefix("draw:") &&
            WorkshopArtwork.image(editor.artwork, weight: recipe.weight, source: source) != nil
        _drawing = State(initialValue: editor)
        _layer = State(initialValue: decorate ? .overlay : .artwork)
        _tool = State(initialValue: decorate ? .star : .pen)
    }

    private var valid: Bool {
        guard WorkshopArtwork.image(drawing.artwork, weight: original.weight, source: source) != nil else { return false }
        guard let accent = drawing.path(in: .overlay) else { return true }
        return WorkshopArtwork.image(accent, weight: original.weight, source: nil) != nil
    }

    private var hint: String {
        if let message { return message }
        if !valid { return L("canvas.empty") }
        if layer == .artwork && drawing.path(in: layer) == nil { return L("canvas.replace") }
        return tool.isStamp ? L("canvas.place") : L("canvas.drag")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(L("canvas.title")).font(.title2.bold())
                if original.state != .still {
                    Text(active ? L("studio.on") : L("studio.off")).foregroundStyle(.secondary)
                }
                Spacer()
                Button { drawing.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!drawing.canUndo).keyboardShortcut("z", modifiers: .command)
                    .accessibilityLabel(L("canvas.undo")).help(L("canvas.undo"))
                Button { drawing.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!drawing.canRedo).keyboardShortcut("z", modifiers: [.command, .shift])
                    .accessibilityLabel(L("canvas.redo")).help(L("canvas.redo"))
                Button(L("canvas.clear")) { try? drawing.replace(nil, in: layer) }
                    .disabled(drawing.path(in: layer) == nil)
            }
            HStack(alignment: .top, spacing: 18) {
                surface
                VStack(alignment: .leading, spacing: 10) {
                    Picker(L("canvas.layer"), selection: $layer) {
                        Text(L("canvas.base")).tag(IconDrawing.Layer.artwork)
                        Text(L("canvas.overlay")).tag(IconDrawing.Layer.overlay)
                    }.labelsHidden().pickerStyle(.segmented)
                    .onChange(of: layer) { _, new in
                        tool = new == .artwork ? .pen : .star
                        message = nil
                    }
                    tools
                    if tool.isStamp {
                        HStack {
                            Text(L("canvas.size"))
                            Slider(value: $stampSize, in: 4...18, step: 1) { Text(L("canvas.size")) }
                                .labelsHidden()
                            Text("\(Int(stampSize))").monospacedDigit().frame(width: 22)
                        }.controlSize(.small)
                    } else if tool == .rectangle || tool == .ellipse {
                        Toggle(L("canvas.solid"), isOn: $filled)
                    }
                    if layer == .overlay {
                        HStack {
                            Toggle(L("canvas.accentColor"), isOn: Binding(get: { drawing.overlayColor != nil },
                                set: { drawing.setOverlayColor($0 ? "#F04D68" : nil) }))
                            Spacer()
                            if let color = drawing.overlayColor {
                                ColorPicker(L("canvas.accentColor"), selection: Binding(get: {
                                    ShelfTint(hex: color)?.color ?? .red
                                }, set: { drawing.setOverlayColor(ShelfTint(color: $0)?.hex) }), supportsOpacity: false)
                                    .labelsHidden()
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        sample(dark: false)
                        sample(dark: true)
                    }.accessibilityLabel(L("studio.preview"))
                    Button(L("studio.editVectorPath")) { editingPath = true }
                        .controlSize(.small)
                        .popover(isPresented: $editingPath) {
                            VectorPathEditor(text: drawing.path(in: layer) ?? "draw:stroke M ") { path in
                                try? drawing.replace(path, in: layer)
                                editingPath = false
                            }
                        }
                }.frame(height: 264)
            }
            HStack(spacing: 10) {
                Text(hint).font(.callout).foregroundStyle(message == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 34, alignment: .leading)
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("studio.updatePreview")) { save(drawing.recipe); dismiss() }
                    .buttonStyle(.borderedProminent).tint(Color.mbarAccent).keyboardShortcut(.defaultAction)
                    .disabled(!valid || drawing.recipe == original)
            }
        }
        .padding(18).frame(width: 546)
        .interactiveDismissDisabled(drawing.recipe != original)
        .onChange(of: drawing.recipe) { _, _ in message = nil }
    }

    private var tools: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 5), spacing: 5) {
            ForEach(IconDrawing.Tool.allCases, id: \.self) { candidate in
                let selected = tool == candidate
                Button {
                    tool = candidate
                    message = nil
                } label: {
                    Image(systemName: candidate.icon).font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .background(selected ? Color.mbarAccent : .primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(candidate.title).accessibilityLabel(candidate.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func sample(dark: Bool) -> some View {
        var recipe = drawing.recipe
        recipe.motion = .none
        var theme = ShelfAppearancePreset.builtIns[0].appearance
        theme.material = .color
        theme.gradient = .none
        theme.tint = dark ? .black : .white
        theme.opacity = 1
        return HStack(spacing: 15) {
            ForEach([18, 32], id: \.self) { size in
                if valid {
                    WorkshopGlyph(recipe: recipe, active: active, hovered: false, source: source,
                                  appearance: theme, style: .init()).frame(width: CGFloat(size), height: CGFloat(size))
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(Color(white: dark ? 0.11 : 0.96), in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.08)) }
    }

    private var mark: String? {
        IconDrawing.mark(tool: tool, points: points, size: stampSize, filled: filled)
    }

    private var surface: some View {
        let baseTint = (active ? original.onColor : original.offColor).flatMap(ShelfTint.init(hex:))
        let dark = baseTint.map { $0.luminance > 0.179 } ?? (scheme == .dark)
        let base = baseTint?.color ?? Color.primary
        let accent = drawing.overlayColor.flatMap(ShelfTint.init(hex:))?.color ?? base
        return ZStack {
            Canvas { context, size in
                for n in 1..<24 {
                    let x = CGFloat(n) * size.width / 24
                    var lines = Path()
                    lines.move(to: CGPoint(x: x, y: 0)); lines.addLine(to: CGPoint(x: x, y: size.height))
                    lines.move(to: CGPoint(x: 0, y: x)); lines.addLine(to: CGPoint(x: size.width, y: x))
                    context.stroke(lines, with: .color(.primary.opacity(n % 6 == 0 ? 0.16 : 0.055)), lineWidth: 0.7)
                }
            }
            if layer == .overlay, drawing.path(in: .artwork) == nil,
               let image = WorkshopArtwork.image(drawing.artwork, weight: original.weight, source: source) {
                Image(nsImage: image).renderingMode(image.isTemplate ? .template : .original)
                    .resizable().scaledToFit().foregroundStyle(base)
            }
            Canvas { context, size in
                context.scaleBy(x: size.width / 24, y: size.height / 24)
                let width: CGFloat = original.weight == .light ? 1.4 : original.weight == .regular ? 2 : 2.8
                for part in [IconDrawing.Layer.artwork, .overlay] {
                    var paths = [drawing.path(in: part)].compactMap { $0 }
                    if layer == part, let mark { paths.append("draw:" + mark) }
                    for path in paths {
                        for shape in (try? IconRecipe.paths(path)) ?? [] {
                            let paint = GraphicsContext.Shading.color(part == .overlay ? accent : base)
                            if shape.fill { context.fill(Path(shape.path), with: paint, style: FillStyle(eoFill: true)) }
                            else {
                                context.stroke(Path(shape.path), with: paint,
                                               style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 264, height: 264)
        .background(Color(white: dark ? 0.12 : 0.985))
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.primary.opacity(0.13)) }
        .environment(\.colorScheme, dark ? .dark : .light)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(L("canvas.title"))
        .accessibilityHint(hint)
        .gesture(DragGesture(minimumDistance: 0).updating($tracking) { _, active, _ in active = true }
            .onChanged { event in track(event) }
            .onEnded { event in
                track(event)
                if let mark {
                    do { try drawing.append(mark, in: layer) }
                    catch { message = error.localizedDescription }
                }
                points.removeAll(keepingCapacity: true)
            })
        .onChange(of: tracking) { _, now in if !now { points.removeAll(keepingCapacity: true) } }
    }

    private func track(_ event: DragGesture.Value) {
        func scaled(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(24, max(0, point.x / 11)), y: min(24, max(0, point.y / 11)))
        }
        let current = scaled(event.location)
        let start = scaled(event.startLocation)
        if tool == .pen {
            if points.first != start { points = [start] }
            if points.count >= 512 { points = stride(from: 0, to: points.count, by: 2).map { points[$0] } }
            points.append(current)
        } else { points = [start, current] }
    }
}

private extension IconDrawing.Tool {
    var icon: String {
        switch self {
        case .pen: return "pencil.tip"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .ellipse: return "oval"
        case .dot: return "circle.fill"
        case .star: return "star.fill"
        case .heart: return "heart.fill"
        case .sparkle: return "sparkle"
        case .bolt: return "bolt.fill"
        case .check: return "checkmark"
        }
    }
    var title: String {
        switch self {
        case .pen: return L("canvas.pen")
        case .line: return L("canvas.line")
        case .rectangle: return L("canvas.rectangle")
        case .ellipse: return L("canvas.ellipse")
        case .dot: return L("canvas.dot")
        case .star: return L("canvas.star")
        case .heart: return L("studio.heart")
        case .sparkle: return L("canvas.sparkle")
        case .bolt: return L("canvas.bolt")
        case .check: return L("canvas.check")
        }
    }
}
