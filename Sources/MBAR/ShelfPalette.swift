import AppKit
import MBARCore
import SwiftUI

extension ShelfTint {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

    init?(color: Color) {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        self.init(red: Double(rgb.redComponent), green: Double(rgb.greenComponent), blue: Double(rgb.blueComponent))
    }
}

extension ShelfAppearance {
    /// Use the live glass sampler only where a fixed foreground can't be
    /// derived from the chosen colors or system material.
    var samplesBackground: Bool {
        guard iconTreatment == .automatic else { return false }
        if material.usesGlassForeground || backgroundOpacity < 0.62 { return true }
        if material == .color, gradient != .none {
            return (tint.luminance < 0.179) != (endTint.luminance < 0.179)
        }
        return false
    }
}

private struct ShelfPaletteKey: EnvironmentKey {
    static let defaultValue: ShelfAppearance? = nil
}

extension EnvironmentValues {
    var shelfPalette: ShelfAppearance? {
        get { self[ShelfPaletteKey.self] }
        set { self[ShelfPaletteKey.self] = newValue }
    }
}

extension View {
    func shelfInkSurface(_ appearance: ShelfAppearance) -> some View {
        shelfInkSurface(clearGlass: appearance.samplesBackground, treatment: appearance.iconTreatment)
            .environment(\.shelfPalette, appearance)
    }
}

/// A single passive layer supplies either an exact sRGB fill or a two-stop
/// gradient. It never contains the foreground or intercepts a button.
@MainActor final class ShelfColorSurface: NSView {
    private let gradient = CAGradientLayer()
    override func makeBackingLayer() -> CALayer { gradient }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func apply(_ configuration: ShelfAppearance, opaque: Bool) {
        let first = configuration.tint.nsColor.cgColor
        let second = configuration.gradient == .none ? first : configuration.endTint.nsColor.cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        gradient.colors = [first, second]
        switch configuration.gradient {
        case .none, .horizontal:
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
        case .vertical:
            gradient.startPoint = CGPoint(x: 0.5, y: 1)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
        case .diagonal:
            gradient.startPoint = CGPoint(x: 0, y: 1)
            gradient.endPoint = CGPoint(x: 1, y: 0)
        }
        alphaValue = opaque ? 1 : configuration.opacity
    }
}
