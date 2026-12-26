import AppKit
import MBARCore
import SwiftUI

enum PreviewBackground: String, CaseIterable {
    case desktop, light, dark, split
    var title: String {
        switch self {
        case .desktop: return L("scene.scenery")
        case .light: return L("scene.light")
        case .dark: return L("scene.dark")
        case .split: return L("scene.compare")
        }
    }
}

struct ShelfAppearancePreview: View {
    @ObservedObject var model: AppModel
    let background: PreviewBackground
    var height: CGFloat = 108

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PreviewScene(background: background)
                if background == .split {
                    HStack(spacing: 0) {
                        preview(width: max(1, proxy.size.width / 2 - 20))
                        preview(width: max(1, proxy.size.width / 2 - 20))
                    }
                } else {
                    preview(width: max(1, proxy.size.width - 28))
                }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.09)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("scene.shelfMaterialPreview"))
        .accessibilityValue(model.shelfAppearance.material.title + L("punctuation.comma") + background.title)
    }

    private func preview(width: CGFloat) -> some View {
        let sample = ShelfMaterialSample(model: model, available: width)
        return sample.frame(width: sample.size.width, height: sample.size.height)
            .frame(maxWidth: .infinity)
    }
}

private struct PreviewScene: View {
    let background: PreviewBackground

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            if background != .desktop {
                let dark = Color(.sRGB, white: 24 / 255, opacity: 1)
                let light = Color(.sRGB, white: 232 / 255, opacity: 1)
                context.fill(Path(bounds), with: .color(background == .dark ? dark : light))
                if background == .split {
                    context.fill(Path(CGRect(x: 0, y: 0, width: bounds.midX, height: size.height)), with: .color(dark))
                }
                return
            }
            // Broad tonal changes and small ridges reveal how much scenery
            // the current material transmits, without relying on a bitmap.
            let w = size.width, h = size.height
            context.fill(Path(bounds), with: .linearGradient(
                Gradient(colors: [Color(red: 0.16, green: 0.36, blue: 0.51),
                                  Color(red: 0.58, green: 0.76, blue: 0.80),
                                  Color(red: 0.99, green: 0.81, blue: 0.62)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: h * 0.7)))
            let sun = CGPoint(x: w * 0.82, y: h * 0.32)
            context.fill(Path(bounds), with: .radialGradient(Gradient(colors: [.orange.opacity(0.35), .clear]),
                         center: sun, startRadius: 3, endRadius: h))
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 13, y: sun.y - 13, width: 26, height: 26)),
                         with: .color(Color(red: 1, green: 0.96, blue: 0.79)))
            func mountain(_ phase: CGFloat, baseline: CGFloat, peak: CGFloat, color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for step in 0...160 {
                    let t = CGFloat(step) / 160
                    let slopes = 0.10 * sin(t * 12 + phase) + 0.06 * cos(t * 23 + phase)
                    let ridges = 0.025 * cos(t * 52 + phase) + 0.013 * sin(t * 139 + phase)
                    let elevation = peak * exp(-pow((t - 0.21) / 0.19, 2))
                    path.addLine(to: CGPoint(x: w * t, y: h * (baseline + slopes + ridges - elevation)))
                }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            mountain(1.2, baseline: 0.56, peak: 0.26, color: Color(red: 0.42, green: 0.58, blue: 0.64).opacity(0.78))
            mountain(3.7, baseline: 0.67, peak: 0.16, color: Color(red: 0.21, green: 0.43, blue: 0.50))
            mountain(2.6, baseline: 0.82, peak: 0.12, color: Color(red: 0.10, green: 0.31, blue: 0.37))
            mountain(5.1, baseline: 0.95, peak: 0.24, color: Color(red: 0.06, green: 0.22, blue: 0.26))
        }
    }
}

/// Uses the live shelf renderer, with a bounded set of already available
/// images. Previewing a theme must never start a capture, reveal or scan.
private struct ShelfMaterialSample: NSViewRepresentable {
    private struct Artwork: Equatable {
        let image: NSImage?
        let recipe: IconRecipe?
        let symbol: String
        let preserveOriginal: Bool
        let style: ShelfItemStyle
        let glyph: CGSize
        let width: CGFloat
    }

    private let row: SampleIcons
    let size: CGSize

    init(model: AppModel, available: CGFloat) {
        let scale = model.shelfIconScale
        let spacing = model.shelfSpacing
        let showsLock = model.shelfLock.showsButton
        var drawings = [Artwork]()
        let reserve = 2 * ShelfMetrics.stripInset + (showsLock ? 68 : 38)
        var remaining = max(24, available - reserve)
        func add(_ image: NSImage?, symbol: String = "", preserve: Bool = false, style: ShelfItemStyle = .init(), recipe: IconRecipe? = nil) {
            let useSourceSize = recipe == nil || (recipe?.off == "source" && recipe?.on == "source")
            let ideal = ShelfMetrics.glyphSize(useSourceSize ? image?.size : nil, scale: style.scale ?? scale)
            let factor = min(1, 36 / ideal.height, (available - reserve - 4) / ideal.width)
            guard factor > 0 else { return }
            let glyph = CGSize(width: ideal.width * factor, height: ideal.height * factor)
            let width = max(24, ceil(glyph.width) + 4)
            guard remaining >= width else { return }
            drawings.append(.init(image: image, recipe: recipe, symbol: symbol, preserveOriginal: preserve, style: style, glyph: glyph, width: width))
            remaining -= width + spacing.points
        }
        for item in model.collected {
            guard drawings.count < 8, remaining >= 24 else { break }
            let recipe = model.iconRecipes[item.bundle]
            let image = model.appearancePreviewImage(for: item)
            if image != nil || recipe?.usesSource == false {
                add(image, preserve: model.iconLibrary.hasOverride(item.bundle), style: model.itemStyle(item.bundle), recipe: recipe)
            }
        }
        if drawings.isEmpty {
            for symbol in ["moon.stars.fill", "waveform", "headphones", "cup.and.saucer", "sun.max", "circle.grid.3x3.fill", "display"] {
                add(nil, symbol: symbol)
            }
        }
        let tallest = drawings.map(\.glyph.height).max() ?? 0
        size = ShelfMetrics.size(style: .strip, itemWidths: drawings.map(\.width),
                                 available: CGSize(width: available, height: 80), showsLock: showsLock,
                                 scale: scale, tallestGlyphHeight: tallest, spacing: spacing)
        row = SampleIcons(appearance: model.shelfAppearance, artwork: drawings, spacing: spacing,
                          side: model.shelfToolsSide, showsLock: showsLock, locked: model.shelfLock.isLocked)
    }

    func makeNSView(context: Context) -> ShelfBackdrop {
        let content = NSHostingView(rootView: row)
        return ShelfBackdrop(frame: .zero, configuration: row.appearance, content: content, blendingMode: .withinWindow)
    }
    func updateNSView(_ backdrop: ShelfBackdrop, context: Context) {
        backdrop.apply(row.appearance)
        if let host = backdrop.content as? NSHostingView<SampleIcons>, host.rootView != row {
            host.rootView = row
        }
    }

    private struct SampleIcons: View, Equatable {
        let appearance: ShelfAppearance
        let artwork: [Artwork]
        let spacing: ShelfSpacing
        let side: ShelfToolsSide
        let showsLock: Bool
        let locked: Bool
        private var glass: Bool { appearance.material.usesGlassForeground }

        var body: some View {
            HStack(spacing: 2) {
                if side == .left { tools; Divider().frame(height: 16) }
                HStack(spacing: spacing.points) {
                    ForEach(artwork.indices, id: \.self) { index in
                        let entry = artwork[index]
                        Group {
                            if let recipe = entry.recipe {
                                WorkshopGlyph(recipe: recipe, active: false, hovered: false, source: entry.image,
                                              appearance: appearance, style: entry.style, preserveOriginal: entry.preserveOriginal)
                            } else if let image = entry.image {
                                ShelfItemGlyph(image: image, appearance: appearance, style: entry.style,
                                               preserveOriginal: entry.preserveOriginal)
                            } else {
                                ShelfGlyph(systemName: entry.symbol, onClearGlass: glass, treatment: appearance.iconTreatment)
                            }
                        }
                        .frame(width: entry.glyph.width, height: entry.glyph.height)
                        .frame(width: entry.width)
                    }
                }.frame(maxWidth: .infinity)
                if side == .right { Divider().frame(height: 16); tools }
            }
            .padding(.horizontal, ShelfMetrics.stripInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .shelfInkSurface(appearance)
        }

        @ViewBuilder var tools: some View {
            if showsLock {
                ShelfGlyph(systemName: locked ? "lock.fill" : "lock.open", onClearGlass: glass,
                           treatment: appearance.iconTreatment, selected: locked)
                    .frame(width: 14, height: 14).frame(width: 28, height: 28)
            }
            ShelfGlyph(systemName: "gearshape", onClearGlass: glass, treatment: appearance.iconTreatment)
                .frame(width: 14, height: 14).frame(width: 28, height: 28)
        }
    }
}
