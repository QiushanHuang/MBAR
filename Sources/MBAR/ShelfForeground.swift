import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import MBARCore

private struct CollectsInk: EnvironmentKey { static let defaultValue = false }
private struct ScrollingInk: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var collectsShelfInk: Bool {
        get { self[CollectsInk.self] }
        set { self[CollectsInk.self] = newValue }
    }
    var scrollingShelfInk: Bool {
        get { self[ScrollingInk.self] }
        set { self[ScrollingInk.self] = newValue }
    }
}

private enum InkRegion {
    case artwork(Anchor<CGRect>, AnyView, opacity: Double, scrolling: Bool)
    case viewport(Anchor<CGRect>)
}

private struct ShelfInkRegions: PreferenceKey {
    static var defaultValue: [InkRegion] { [] }
    static func reduce(value: inout [InkRegion], nextValue: () -> [InkRegion]) {
        value.append(contentsOf: nextValue())
    }
}

/// Reduce the live material to one luminance sample per *whole* symbol or
/// label. Only its original alpha mask determines the shape of the final ink.
@available(macOS 26, *)
private struct MaterialInkField: NSViewRepresentable {
    let size: CGSize
    var keyline = false
    @Environment(\.displayScale) private var displayScale

    final class InkView: NSGlassEffectView {
        private var sampleSize: CGSize = .zero
        private var samplesKeyline = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // Opposite ink for the rim; alpha is zero on uniform backgrounds
        // and ramps up when both light and dark occupy the sampled region.
        private static let levels = 16
        private static let edgePalette: Data = {
            let ramp: [Float] = (0..<levels).flatMap { i in
                let fraction = Float(i) / Float(levels - 1)
                let alpha = min(1, min(fraction, 1 - fraction) * 6)
                let channel: Float = i * 2 < levels ? 0 : alpha
                return [channel, channel, channel, alpha]
            }
            // The input is grayscale. Replicate the 1D ramp across G and B.
            let rgba = Array(repeating: ramp, count: levels * levels).flatMap { $0 }
            return rgba.withUnsafeBytes { Data($0) }
        }()

        func sample(_ size: CGSize, keyline: Bool) {
            guard size.width > 0, size.height > 0, sampleSize != size || samplesKeyline != keyline else { return }
            sampleSize = size
            samplesKeyline = keyline
            let extent = CGRect(origin: .zero, size: size)
            let average = CIFilter.areaAverage()
            average.extent = extent
            // CIAreaAverage yields one texel. Extend that texel before deciding
            // polarity so a background boundary cannot run through the artwork.
            let extend = CIFilter.affineClamp()
            let crop = CIFilter(name: "CICrop")!
            crop.setValue(CIVector(cgRect: extent), forKey: "inputRectangle")
            let luma = CIFilter.colorMatrix()
            let weights = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
            luma.rVector = weights
            luma.gVector = weights
            luma.bVector = weights
            let threshold = CIFilter.colorThreshold()
            threshold.threshold = 0.16
            let sampling = [luma, threshold, average, extend, crop] as [CIFilter]
            if keyline {
                let edge = CIFilter.colorCube()
                edge.cubeDimension = Float(Self.levels)
                edge.cubeData = Self.edgePalette
                contentFilters = sampling + [edge]
            } else {
                let majority = CIFilter.colorThreshold()
                majority.threshold = 0.5
                // Active NSGlassEffectView has size-dependent coverage. Use only
                // its *polarity*. The artwork mask supplies alpha exactly once.
                let ink = CIFilter.colorMatrix()
                ink.rVector = CIVector(x: -1, y: 0, z: 0, w: 0)
                ink.gVector = CIVector(x: 0, y: -1, z: 0, w: 0)
                ink.bVector = CIVector(x: 0, y: 0, z: -1, w: 0)
                ink.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
                ink.biasVector = CIVector(x: 1, y: 1, z: 1, w: 1)
                contentFilters = sampling + [majority, ink]
            }
        }
    }

    func makeNSView(context: Context) -> InkView {
        let field = InkView()
        field.style = .clear
        field.cornerRadius = 0
        field.contentView = NSView()
        field.appearance = NSAppearance(named: .darkAqua)
        field.setAccessibilityElement(false)
        return field
    }
    func updateNSView(_ view: InkView, context: Context) {
        view.sample(CGSize(width: ceil(size.width * displayScale), height: ceil(size.height * displayScale)), keyline: keyline)
    }
}

extension View {
    /// Only visible ink regions sample the backdrop. Native buttons,
    /// full-color artwork and hit testing stay in their normal view hierarchy.
    func shelfInkSurface(clearGlass: Bool, treatment: ShelfIconTreatment) -> some View {
        modifier(ShelfInkSurface(clearGlass: clearGlass, treatment: treatment))
    }

    /// Resolve scroll bounds alongside the glyph anchors, so out-of-view rows
    /// cannot paint into the fixed toolbar or the footer.
    func shelfInkViewport() -> some View {
        environment(\.scrollingShelfInk, true)
            .transformAnchorPreference(key: ShelfInkRegions.self, value: .bounds) { regions, bounds in
                regions.append(.viewport(bounds))
            }
    }

    func shelfInk(clearGlass: Bool, treatment: ShelfIconTreatment,
                  secondary: Bool = false, selected: Bool = false, glyph: Bool = false) -> some View {
        ShelfInk(content: self, clearGlass: clearGlass, treatment: treatment, secondary: secondary, selected: selected, glyph: glyph)
    }
}

private struct ShelfInk<Shape: View>: View {
    let content: Shape
    let clearGlass: Bool
    let treatment: ShelfIconTreatment
    let secondary: Bool
    let selected: Bool
    let glyph: Bool
    @Environment(\.shelfPalette) private var palette
    @Environment(\.collectsShelfInk) private var collects
    @Environment(\.scrollingShelfInk) private var scrolling
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    private var ink: ShelfTint {
        if treatment == .custom { return palette?.iconTint ?? .sea }
        let applied = treatment == .automatic
            ? palette?.automaticInk(darkSystem: scheme == .dark, opaque: reduced || contrast == .increased) ?? .system
            : treatment
        let dark = applied == .darkInk || (applied == .system && scheme == .light)
        return dark ? .black : .white
    }

    var body: some View {
        let strength = contrast == .increased ? 1 : (glyph ? palette?.iconOpacity ?? 1 : secondary ? 0.86 : 1)
        if !reduced && collects && treatment == .automatic {
            content.foregroundStyle(Color.clear)
                .anchorPreference(key: ShelfInkRegions.self, value: .bounds) { anchor in
                    [.artwork(anchor, AnyView(content.foregroundStyle(.white)), opacity: strength, scrolling: scrolling)]
                }
        } else if palette != nil || treatment != .automatic {
            let tint = ink
            let halo = (clearGlass || palette?.samplesBackground == true) && !reduced
            content.foregroundStyle(tint.color)
                .shadow(color: (tint.luminance < 0.179 ? Color.white : Color.black).opacity(halo ? 0.82 : 0),
                        radius: halo ? 0.85 : 0, y: 0.5)
                .opacity(strength)
        } else {
            content.foregroundStyle(selected ? Color.accentColor : (secondary ? Color.secondary : Color.primary))
        }
    }
}

private struct InkPlacement: Identifiable {
    let id: Int
    let artwork: AnyView
    let frame: CGRect
    let visible: CGRect
    let opacity: Double

    /// Preserve the offset of partially visible glyphs. Clip both masks so
    /// scrolling content can never spill onto the fixed toolbar.
    @ViewBuilder func mask(edge: Bool) -> some View {
        let shape = artwork.frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX - visible.minX, y: frame.minY - visible.minY)
            .frame(width: visible.width, height: visible.height, alignment: .topLeading)
            .clipped()
        if edge {
            ZStack {
                shape.blur(radius: 1.1)
                shape.blendMode(.destinationOut)
            }.compositingGroup().opacity(opacity).clipped()
        } else {
            shape.opacity(opacity)
        }
    }
}

@available(macOS 26, *)
private struct AdaptiveInk: View {
    let size: CGSize
    let drawings: [InkPlacement]
    let wholeShelf: Bool

    var body: some View {
        if wholeShelf {
            // One decision for all visible symbols and labels. The number of
            // material views stays at two, including the contrast outline.
            ZStack {
                MaterialInkField(size: size, keyline: true).mask { combinedMask(edge: true) }
                MaterialInkField(size: size).mask { combinedMask(edge: false) }
            }.frame(width: size.width, height: size.height)
        } else {
            ZStack(alignment: .topLeading) {
                ForEach(drawings) { drawing in
                    let box = drawing.visible
                    ZStack {
                        MaterialInkField(size: box.size, keyline: true).mask { drawing.mask(edge: true) }
                        MaterialInkField(size: box.size).mask { drawing.mask(edge: false) }
                    }
                    .frame(width: box.width, height: box.height)
                    .clipped()
                    .position(x: box.midX, y: box.midY)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    private func combinedMask(edge: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(drawings) { drawing in
                let box = drawing.visible
                drawing.mask(edge: edge).position(x: box.midX, y: box.midY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private struct ShelfInkSurface: ViewModifier {
    let clearGlass: Bool
    let treatment: ShelfIconTreatment
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.shelfPalette) private var palette

    func body(content: Content) -> some View {
        let enabled: Bool
        if #available(macOS 26, *) { enabled = clearGlass && !reduced && treatment == .automatic }
        else { enabled = false }
        return content
            .environment(\.collectsShelfInk, enabled)
            .overlayPreferenceValue(ShelfInkRegions.self) { regions in
                if #available(macOS 26, *), enabled, !regions.isEmpty {
                    GeometryReader { proxy in
                        let drawings = visibleArt(regions, in: proxy)
                        if !drawings.isEmpty {
                            AdaptiveInk(size: proxy.size, drawings: drawings, wholeShelf: palette?.wholeShelfInk == true)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }

    private func visibleArt(_ regions: [InkRegion], in proxy: GeometryProxy) -> [InkPlacement] {
        let panel = CGRect(origin: .zero, size: proxy.size)
        var viewport = panel
        for region in regions {
            if case let .viewport(anchor) = region { viewport = proxy[anchor].intersection(panel); break }
        }
        return regions.enumerated().compactMap { index, region in
            guard case let .artwork(anchor, artwork, opacity, scrolling) = region else { return nil }
            let frame = proxy[anchor]
            let visible = frame.intersection(scrolling ? viewport : panel)
            guard !visible.isEmpty else { return nil }
            return InkPlacement(id: index, artwork: artwork, frame: frame, visible: visible, opacity: opacity)
        }
    }
}
