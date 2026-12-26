import CoreGraphics
import Foundation

/// Portable artwork, never an executable script or a file reference.
public struct IconRecipe: Equatable, Codable, Sendable {
    public static let awakeBundle = "info.marcel-dierkes.KeepingYouAwake"
    public enum State: String, Codable, CaseIterable, Sendable { case still, hover, press, toggle, keepAwake }
    public enum Motion: String, Codable, CaseIterable, Sendable { case none, spin, pulse, bob, swing }
    public enum Trigger: String, Codable, CaseIterable, Sendable { case hover, always, active }
    public enum Weight: String, Codable, CaseIterable, Sendable { case light, regular, bold }
    public let version: Int
    public var off: String
    public var on: String
    public var offColor: String?
    public var onColor: String?
    public var state: State
    public var weight: Weight
    public var motion: Motion
    public var trigger: Trigger
    public var seconds: Double
    // Keep the base symbol or live image intact. Missing layers decode as nil
    // for all recipes created before the drawing editor was added.
    public var offOverlay: String?
    public var onOverlay: String?
    public var offOverlayColor: String?
    public var onOverlayColor: String?

    public init(off: String = "source", on: String = "source", offColor: String? = nil, onColor: String? = nil,
                state: State = .still, weight: Weight = .regular, motion: Motion = .none,
                trigger: Trigger = .hover, seconds: Double = 1.6,
                offOverlay: String? = nil, onOverlay: String? = nil,
                offOverlayColor: String? = nil, onOverlayColor: String? = nil) {
        version = 1
        self.off = off
        self.on = on
        self.offColor = offColor
        self.onColor = onColor
        self.state = state
        self.weight = weight
        self.motion = motion
        self.trigger = trigger
        self.seconds = seconds
        self.offOverlay = offOverlay
        self.onOverlay = onOverlay
        self.offOverlayColor = offOverlayColor
        self.onOverlayColor = onOverlayColor
    }

    public var usesSource: Bool { off == "source" || (state != .still && on == "source") }

    public static func coffee(bundle: String) -> Self {
        .init(off: "cup.and.saucer", on: "cup.and.saucer.fill",
              state: bundle == awakeBundle ? .keepAwake : .toggle, motion: .bob, trigger: .hover)
    }

    public func isOn(hover: Bool, pressed: Bool, toggled: Bool, awake: Bool?) -> Bool? {
        switch state {
        case .still: return false
        case .hover: return hover
        case .press: return pressed
        case .toggle: return toggled
        case .keepAwake: return awake
        }
    }
    public func effect(active: Bool, hovered: Bool, reduced: Bool) -> Motion {
        guard !reduced, trigger == .always || (trigger == .active && active) || (trigger == .hover && hovered)
        else { return .none }
        return motion
    }

    public struct Invalid: LocalizedError {
        public let errorDescription: String?
        public init(_ message: String) { errorDescription = message }
    }
    public func validate(bundle: String) throws {
        guard version == 1 else { throw Invalid(L("recipe.onlyVersion1IconRecipesAre")) }
        guard state != .keepAwake || bundle == Self.awakeBundle else { throw Invalid(L("recipe.sleepStatusIsAvailableOnlyFor")) }
        guard seconds.isFinite && (0.5...8).contains(seconds) else { throw Invalid(L("recipe.invalidPeriod")) }
        guard motion == .none || trigger != .active || state != .still else { throw Invalid(L("recipe.staticIconsHaveNoOnState")) }
        for code in [offColor, onColor, offOverlayColor, onOverlayColor].compactMap({ $0 }) {
            guard ShelfTint(hex: code) != nil else { throw Invalid(L("recipe.useRGBOrRRGGBBForColors")) }
        }
        for (path, color) in [(offOverlay, offOverlayColor), (onOverlay, onOverlayColor)] {
            if let path { _ = try Self.paths(path) }
            else if color != nil { throw Invalid(L("canvas.missingPath")) }
        }
        for name in [off, on] {
            if name.hasPrefix("draw:") { _ = try Self.paths(name); continue }
            guard !name.isEmpty, name.utf8.count <= 96,
                  name.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 46 }),
                  !name.contains("..") else { throw Invalid(L("recipe.enterASystemSymbolNameSource")) }
        }
        // Entered multi-line paths can expand as escaped JSON. A design saved
        // here must also fit the file and preferences importer on next launch.
        if (offOverlay != nil || onOverlay != nil), json.utf8.count > 16384 {
            throw Invalid(L("recipe.theRecipeExceeds16KB"))
        }
    }
    public static func parse(_ input: String, bundle: String) throws -> Self {
        guard input.utf8.count <= 16384 else { throw Invalid(L("recipe.theRecipeExceeds16KB")) }
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fence = String(repeating: "\u{60}", count: 3)
        if text.hasPrefix(fence), text.hasSuffix(fence), let start = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: start)...].dropLast(3))
        }
        let data = Data(text.utf8)
        let allowed: Set<String> = ["version","off","on","offColor","onColor","state","weight","motion","trigger","seconds",
                                    "offOverlay","onOverlay","offOverlayColor","onOverlayColor"]
        guard let fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(fields.keys).isSubset(of: allowed),
              let value = try? JSONDecoder().decode(Self.self, from: data) else {
            throw Invalid(L("recipe.invalidRecipePasteOneCompleteMBAR"))
        }
        try value.validate(bundle: bundle)
        return value
    }
    public var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Absolute M/L/Q/C/Z commands only. Every path has its own fill or stroke.
    public static func paths(_ name: String) throws -> [(fill: Bool, path: CGPath)] {
        let bad = Invalid(L("recipe.useA2424CanvasStart"))
        guard name.hasPrefix("draw:"), name.utf8.count <= 3072 else { throw bad }
        let parts = name.dropFirst(5).split(separator: "|", omittingEmptySubsequences: false)
        guard (1...16).contains(parts.count) else { throw bad }
        return try parts.map { part in
            let tokens = part.split(whereSeparator: \.isWhitespace)
            guard (5...256).contains(tokens.count), tokens[0] == "fill" || tokens[0] == "stroke", tokens[1] == "M" else { throw bad }
            var i = 1
            func point() throws -> CGPoint {
                guard i + 1 < tokens.count, let x = Double(tokens[i]), let y = Double(tokens[i+1]),
                      (0...24).contains(x), (0...24).contains(y) else { throw bad }
                i += 2
                return CGPoint(x: x, y: y)
            }
            let path = CGMutablePath()
            while i < tokens.count {
                let command = tokens[i]
                i += 1
                switch command {
                case "M": path.move(to: try point())
                case "L": path.addLine(to: try point())
                case "Q":
                    let cp = try point()
                    path.addQuadCurve(to: try point(), control: cp)
                case "C":
                    let c1 = try point(), c2 = try point()
                    path.addCurve(to: try point(), control1: c1, control2: c2)
                case "Z": path.closeSubpath()
                default: throw bad
                }
            }
            guard !path.isEmpty, max(path.boundingBox.width, path.boundingBox.height) >= 0.5 else { throw bad }
            return (tokens[0] == "fill", path)
        }
    }

    public func prompt(brief: String, bundle: String, original: Bool) -> String {
        let source = original ? L("recipe.useSourceToReferenceTheIcon") : L("recipe.thereIsNoSavedImageDo")
        let stateNote = bundle == Self.awakeBundle
            ? L("recipe.forKeepingYouAwakeUseKeepAwakeToFollow")
            : L("recipe.doNotUseKeepAwakeAToggle")
        return L("recipe.prompt", String(brief.prefix(600)), source, stateNote + "\n" + L("canvas.prompt"), json)
    }
}
