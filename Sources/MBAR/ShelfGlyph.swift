import AppKit
import MBARCore
import SwiftUI

/// Keep per-app decisions local to the image. Labels and controls always use
/// the shelf's palette. A fixed custom color opts out of adaptive sampling.
struct ShelfItemGlyph: View {
    let image: NSImage?
    let appearance: ShelfAppearance
    let style: ShelfItemStyle
    let preserveOriginal: Bool
    var motion = WorkshopMotion()
    var cutout: NSImage? = nil

    var body: some View {
        let resolved = style.resolving(appearance)
        ShelfGlyph(image: image, onClearGlass: resolved.material.usesGlassForeground,
                   treatment: resolved.iconTreatment, preservesOriginalInk: preserveOriginal,
                   forceOriginal: style.mode == .original, motion: motion, cutout: cutout)
            .environment(\.shelfPalette, resolved)
    }
}

/// Paint the source exactly once. Some tray drawings encode their eyes, fine lines,
/// and inactive dots entirely in alpha, including intermediate coverage.
struct ShelfGlyph: View {
    private let image: NSImage?
    private let symbol: String
    private let onClearGlass: Bool
    private let treatment: ShelfIconTreatment
    private let selected: Bool
    private let preservesOriginalInk: Bool
    private let forceOriginal: Bool
    private var motion = WorkshopMotion()
    private var cutout: NSImage?
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.shelfPalette) private var palette

    init(image: NSImage?, onClearGlass: Bool, treatment: ShelfIconTreatment = .automatic,
         preservesOriginalInk: Bool = false, forceOriginal: Bool = false, motion: WorkshopMotion = .init(),
         cutout: NSImage? = nil) {
        self.image = image
        self.onClearGlass = onClearGlass
        self.treatment = treatment
        self.preservesOriginalInk = preservesOriginalInk
        self.forceOriginal = forceOriginal
        self.motion = motion
        self.cutout = cutout
        symbol = "circle.dotted"
        selected = false
    }

    init(systemName: String, onClearGlass: Bool, treatment: ShelfIconTreatment = .automatic, selected: Bool = false) {
        image = nil
        symbol = systemName
        self.onClearGlass = onClearGlass
        self.treatment = treatment
        self.selected = selected
        preservesOriginalInk = false
        forceOriginal = false
    }

    var body: some View {
        let unified = !forceOriginal && palette?.monochrome == true
        let artwork = image.map { original in
            unified && !original.isTemplate ? Self.monochromeImage(original) : original
        }
        let template = artwork.map {
            !forceOriginal && ($0.isTemplate ||
            ((onClearGlass || palette != nil) && !preservesOriginalInk && Self.usesSingleInk($0)))
        } ?? true
        let source = artwork.map(Image.init(nsImage:)) ?? Image(systemName: symbol)
        let glyph = source.renderingMode(template ? .template : .original)
            .resizable().interpolation(.high).scaledToFit()
            .workshopMotion(motion)
        if template, let cutout {
            // On clear glass the sampled ink is composited above fixed colors.
            // Remove the accent from the source mask before it is collected.
            ZStack {
                source.renderingMode(.template).resizable().interpolation(.high).scaledToFit()
                Image(nsImage: cutout).renderingMode(.template).resizable().interpolation(.high).scaledToFit()
                    .blendMode(.destinationOut)
            }.compositingGroup().workshopMotion(motion).symbolRenderingMode(.monochrome)
                .shelfInk(clearGlass: onClearGlass, treatment: treatment, selected: selected, glyph: true)
        } else if template {
            glyph.symbolRenderingMode(.monochrome)
                .shelfInk(clearGlass: onClearGlass, treatment: treatment, selected: selected, glyph: true)
        } else if (onClearGlass || palette != nil) && !reduceTransparency, let image {
            // Preserve original RGB; only the edge needs separation from a like-colored background.
            let profile = Self.analysis(of: image)
            let edge = profile.darkArtwork ? Color.white : Color.black
            if profile.singleInk {
                // An explicitly original monochrome image cannot switch ink.
                // Surround its silhouette while keeping its own pixels intact.
                glyph.background {
                    edge.opacity(contrast == .increased ? 1 : 0.80).mask {
                        ZStack {
                            glyph.offset(x: -1)
                            glyph.offset(x: 1)
                            glyph.offset(y: -1)
                            glyph.offset(y: 1)
                            glyph.blendMode(.destinationOut)
                        }.compositingGroup()
                    }
                }.opacity(iconOpacity)
            } else {
                glyph.shadow(color: edge.opacity(contrast == .increased ? 1 : 0.85), radius: 0.85, y: 0.5)
                    .opacity(iconOpacity)
            }
        } else {
            glyph.opacity(iconOpacity)
        }
    }

    private var iconOpacity: Double { contrast == .increased ? 1 : palette?.iconOpacity ?? 1 }

    private final class ArtworkAnalysis: NSObject {
        let singleInk: Bool
        let darkArtwork: Bool
        var mask: NSImage?

        init(_ image: NSImage) {
            guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                singleInk = false
                darkArtwork = true
                return
            }
            singleInk = IconInkProfile.isTemplateCandidate(cg)
            // Area-average premultiplied RGBA without flattening onto black.
            // This swatch only selects the shadow; source pixels are never modified.
            let side = 24
            var pixels = [UInt8](repeating: 0, count: side * side * 4)
            darkArtwork = pixels.withUnsafeMutableBytes { buffer in
                guard let ctx = CGContext(data: buffer.baseAddress, width: side, height: side,
                                          bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                else { return true }
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
                let bytes = buffer.bindMemory(to: UInt8.self)
                var intensity = 0, coverage = 0
                for i in stride(from: 0, to: bytes.count, by: 4) {
                    intensity += 21 * Int(bytes[i]) + 72 * Int(bytes[i + 1]) + 7 * Int(bytes[i + 2])
                    coverage += Int(bytes[i + 3])
                }
                return intensity < 48 * coverage
            }
        }
    }

    @MainActor private static let cache = NSMapTable<NSImage, ArtworkAnalysis>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)

    @MainActor private static func analysis(of image: NSImage) -> ArtworkAnalysis {
        if let cached = cache.object(forKey: image) { return cached }
        let entry = ArtworkAnalysis(image)
        cache.setObject(entry, forKey: image)
        return entry
    }

    @MainActor static func usesSingleInk(_ image: NSImage) -> Bool { analysis(of: image).singleInk }

    @MainActor static func monochromeImage(_ image: NSImage) -> NSImage {
        let entry = analysis(of: image)
        if let mask = entry.mask { return mask }
        // Drawing-handler and vector originals need a Retina representation
        // before converting their colors to a mask. Image-backed sources keep
        // their own pixel grid when AppKit selects the representation.
        let scale = AffineTransform(scale: 2) as NSAffineTransform
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: [.ctm: scale]),
              let bitmap = ShelfMonochrome.mask(for: cg) else { return image }
        let mask = NSImage(cgImage: bitmap, size: image.size)
        mask.isTemplate = true
        entry.mask = mask
        return mask
    }
}
