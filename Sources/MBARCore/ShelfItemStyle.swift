import Foundation

/// Per-application presentation is separate from both the image source and
/// the shared preset. Nil values keep following the global controls.
public struct ShelfItemStyle: Codable, Equatable, Sendable {
    public enum Mode: String, CaseIterable, Codable, Sendable { case inherit, original, foreground, custom }

    public var mode: Mode
    public var tint: ShelfTint
    public var opacity: Double?
    public var scale: Double?

    public init(mode: Mode = .inherit, tint: ShelfTint = .sea, opacity: Double? = nil, scale: Double? = nil) {
        self.mode = mode
        self.tint = tint
        self.opacity = opacity.flatMap { value in
            guard value.isFinite else { return nil }
            let range = ShelfAppearance.iconOpacityRange
            return min(range.upperBound, max(range.lowerBound, value))
        }
        self.scale = scale.flatMap { $0.isFinite ? ShelfIconScale.normalized($0) : nil }
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        self.init(mode: (try? fields.decode(Mode.self, forKey: .mode)) ?? .inherit,
                  tint: (try? fields.decode(ShelfTint.self, forKey: .tint)) ?? .sea,
                  opacity: try? fields.decode(Double.self, forKey: .opacity),
                  scale: try? fields.decode(Double.self, forKey: .scale))
    }

    public var isInherited: Bool { mode == .inherit && opacity == nil && scale == nil }
    public var normalized: Self { .init(mode: mode, tint: tint, opacity: opacity, scale: scale) }

    public func resolving(_ appearance: ShelfAppearance) -> ShelfAppearance {
        var value = appearance
        switch mode {
        case .inherit: break
        case .original: value.monochrome = false
        case .foreground: value.monochrome = true
        case .custom:
            value.monochrome = true
            value.iconTreatment = .custom
            value.iconTint = tint
        }
        if let opacity { value.iconOpacity = opacity }
        return value
    }
}
