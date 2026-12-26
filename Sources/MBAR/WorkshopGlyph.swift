import AppKit
import MBARCore
import SwiftUI

@MainActor enum WorkshopArtwork {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(_ name: String, weight: IconRecipe.Weight, source: NSImage?) -> NSImage? {
        if name == "source" { return source }
        let key = (weight.rawValue + ":" + name) as NSString
        if let saved = cache.object(forKey: key) { return saved }
        let image: NSImage
        let size = CGSize(width: 18, height: 18)
        if name.hasPrefix("draw:") {
            guard let parts = try? IconRecipe.paths(name),
                  let context = CGContext(data: nil, width: 144, height: 144, bitsPerComponent: 8, bytesPerRow: 576,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
            context.translateBy(x: 0, y: 144)
            context.scaleBy(x: 6, y: -6)
            context.setLineWidth(weight == .light ? 1.4 : weight == .bold ? 2.8 : 2)
            context.setLineJoin(.round)
            context.setLineCap(.round)
            for part in parts {
                context.addPath(part.path)
                context.drawPath(using: part.fill ? .eoFill : .stroke)
            }
            guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self),
                  (0..<(144 * 144)).contains(where: { bytes[$0 * 4 + 3] > 100 }),
                  let cg = context.makeImage() else { return nil }
            image = NSImage(cgImage: cg, size: size)
        } else {
            let w: NSFont.Weight = weight == .light ? .light : weight == .bold ? .bold : .regular
            guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil),
                  let configured = symbol.withSymbolConfiguration(.init(pointSize: 18, weight: w)),
                  let copy = configured.copy() as? NSImage else { return nil }
            image = copy
        }
        image.isTemplate = true
        cache.countLimit = 128
        cache.setObject(image, forKey: key)
        return image
    }

    static func validate(_ recipe: IconRecipe, bundle: String, source: NSImage?) throws {
        try recipe.validate(bundle: bundle)
        for name in [recipe.off,recipe.on] {
            if name == "source" && !recipe.usesSource { continue }
            guard image(name, weight: recipe.weight, source: source) != nil else {
                throw IconRecipe.Invalid(name == "source" ? "请先保存来源图标，或改用系统符号。" : "图形不可用，请检查符号名或绘图路径。")
            }
        }
    }
}

struct WorkshopMotion: Equatable {
    var effect: IconRecipe.Motion = .none
    var seconds = 1.6
}

extension View {
    @ViewBuilder func workshopMotion(_ motion: WorkshopMotion) -> some View {
        if motion.effect == .none {
            self
        } else {
            TimelineView(.animation(minimumInterval: 1 / 24)) { clock in
                let period = max(0.5, motion.seconds)
                let t = clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                let wave = sin(t * .pi * 2)
                let angle = motion.effect == .spin ? 360 * t : motion.effect == .swing ? 14 * wave : 0
                let scale = motion.effect == .pulse ? 0.91 + 0.09 * wave : motion.effect == .spin ? 0.84 : 0.92
                self.scaleEffect(scale).rotationEffect(.degrees(angle))
                    .offset(y: motion.effect == .bob ? wave * 1.5 : 0)
            }
        }
    }
}

/// Resolve the chosen artwork before entering the shelf's foreground mask.
/// A fixed color can override the shelf independently in each state.
struct WorkshopGlyph: View {
    let recipe: IconRecipe
    let active: Bool?
    let hovered: Bool
    let source: NSImage?
    let appearance: ShelfAppearance
    let style: ShelfItemStyle
    var preserveOriginal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let name = active.map { $0 ? recipe.on : recipe.off } ?? "questionmark.circle"
        let color = active.flatMap { $0 ? recipe.onColor : recipe.offColor }.flatMap(ShelfTint.init(hex:))
        let image = WorkshopArtwork.image(name, weight: recipe.weight, source: source)
        let effect = recipe.effect(active: active == true, hovered: hovered, reduced: reduceMotion || active == nil)
        let base = name != "source" && style.mode == .original
            ? ShelfItemStyle(mode: .foreground, opacity: style.opacity) : style
        let applied = color.map { ShelfItemStyle(mode: .custom, tint: $0, opacity: style.opacity) } ?? base
        ShelfItemGlyph(image: image, appearance: appearance, style: applied,
                       preserveOriginal: name == "source" && preserveOriginal,
                       motion: WorkshopMotion(effect: effect, seconds: recipe.seconds))
    }
}
