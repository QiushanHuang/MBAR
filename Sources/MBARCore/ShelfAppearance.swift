import Foundation

public enum ShelfMaterial: String, Codable, CaseIterable, Sendable {
    case translucent, frosted, liquid, appleGlass, quietGlass, color

    public var usesGlassForeground: Bool { self == .appleGlass || self == .quietGlass }
}

public enum ShelfIconTreatment: String, Codable, CaseIterable, Sendable {
    case automatic, system, darkInk, lightInk, custom

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "lightPlate": self = .darkInk
        case "darkPlate": self = .lightInk
        default: self = Self(rawValue: value) ?? .automatic
        }
    }
}

public struct ShelfTint: Codable, Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = Self.channel(red)
        self.green = Self.channel(green)
        self.blue = Self.channel(blue)
    }

    fileprivate static func channel(_ value: Double) -> Double {
        value.isFinite ? min(1, max(0, value)) : 0
    }
}

extension ShelfTint {
    public static let white = Self(red: 1, green: 1, blue: 1)
    public static let black = Self(red: 0, green: 0, blue: 0)
    public static let sea = Self(red: 0.06, green: 0.55, blue: 0.54)
    public static let indigo = Self(red: 0.29, green: 0.30, blue: 0.67)

    public init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { return nil }
        if text.count == 3 { text = text.map { "\($0)\($0)" }.joined() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    public var hex: String {
        String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    public var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    public func mixed(with other: Self, amount: Double) -> Self {
        let fraction = Self.channel(amount)
        return Self(red: red + (other.red - red) * fraction, green: green + (other.green - green) * fraction,
                    blue: blue + (other.blue - blue) * fraction)
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        self.init(red: try fields.decode(Double.self, forKey: .red), green: try fields.decode(Double.self, forKey: .green),
                  blue: try fields.decode(Double.self, forKey: .blue))
    }
}

public enum ShelfGradient: String, Codable, CaseIterable, Sendable { case none, horizontal, vertical, diagonal }
public enum ShelfBorder: String, Codable, CaseIterable, Sendable { case automatic, none, custom }

public struct ShelfAppearance: Codable, Equatable, Sendable {
    fileprivate enum CodingKeys: String, CodingKey {
        case material, tint, intensity, opacity, frostAmount, iconTreatment, enhancesLegibility
        case materialOpacity, iconTint, iconOpacity, monochrome, wholeShelfInk, gradient, endTint
        case cornerRadius, border, borderTint, borderOpacity
    }
    public static let defaultFrostAmount = 0.35
    public static let iconOpacityRange = 0.15...1.0
    public static let radiusRange = 0.0...24.0
    public var material: ShelfMaterial
    public var tint: ShelfTint
    public var intensity: Double
    public var opacity: Double
    public var frostAmount: Double
    public var iconTreatment: ShelfIconTreatment
    public var enhancesLegibility: Bool
    public var materialOpacity: Double
    public var iconTint: ShelfTint
    public var iconOpacity: Double
    public var monochrome: Bool
    public var wholeShelfInk: Bool
    public var gradient: ShelfGradient
    public var endTint: ShelfTint
    public var cornerRadius: Double
    public var border: ShelfBorder
    public var borderTint: ShelfTint
    public var borderOpacity: Double

    // Legacy presets always encoded an opacity (usually 0.74) even when their
    // glass material ignored it. Never dim that glass on upgrade.
    public var usesFlatColor: Bool { material == .translucent || material == .color }
    public var backgroundOpacity: Double {
        get { usesFlatColor ? opacity : materialOpacity }
        set {
            if usesFlatColor { opacity = ShelfTint.channel(newValue) }
            else { materialOpacity = ShelfTint.channel(newValue) }
        }
    }

    public init(material: ShelfMaterial, tint: ShelfTint, intensity: Double, opacity: Double = 0.74,
                frostAmount: Double = Self.defaultFrostAmount, iconTreatment: ShelfIconTreatment = .automatic,
                enhancesLegibility: Bool = false, materialOpacity: Double = 1,
                iconTint: ShelfTint = .sea, iconOpacity: Double = 1, monochrome: Bool = false, wholeShelfInk: Bool = false,
                gradient: ShelfGradient = .none, endTint: ShelfTint = .indigo,
                cornerRadius: Double = 16, border: ShelfBorder = .automatic,
                borderTint: ShelfTint = .white, borderOpacity: Double = 0.35) {
        self.material = material
        self.tint = tint
        self.intensity = ShelfTint.channel(intensity)
        self.opacity = opacity.isFinite ? ShelfTint.channel(opacity) : 0.74
        self.frostAmount = ShelfTint.channel(frostAmount)
        self.iconTreatment = iconTreatment
        self.enhancesLegibility = enhancesLegibility
        self.materialOpacity = materialOpacity.isFinite ? ShelfTint.channel(materialOpacity) : 1
        self.iconTint = iconTint
        self.iconOpacity = iconOpacity.isFinite ? max(Self.iconOpacityRange.lowerBound, ShelfTint.channel(iconOpacity)) : 1
        self.monochrome = monochrome
        self.wholeShelfInk = wholeShelfInk
        self.gradient = gradient
        self.endTint = endTint
        self.cornerRadius = cornerRadius.isFinite ? min(Self.radiusRange.upperBound, max(0, cornerRadius)) : 16
        self.border = border
        self.borderTint = borderTint
        self.borderOpacity = ShelfTint.channel(borderOpacity)
    }

    public init(from decoder: Decoder) throws {
        let f = try decoder.container(keyedBy: CodingKeys.self)
        let material = try f.decode(ShelfMaterial.self, forKey: .material)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? f.decode(T.self, forKey: key)) ?? fallback }
        self.init(material: material, tint: try f.decode(ShelfTint.self, forKey: .tint),
                  intensity: try f.decode(Double.self, forKey: .intensity),
                  opacity: read(.opacity, 0.74),
                  frostAmount: read(.frostAmount, material == .appleGlass ? 0 : Self.defaultFrostAmount),
                  iconTreatment: read(.iconTreatment, .automatic), enhancesLegibility: read(.enhancesLegibility, false),
                  materialOpacity: read(.materialOpacity, 1), iconTint: read(.iconTint, .sea),
                  iconOpacity: read(.iconOpacity, 1), monochrome: read(.monochrome, false),
                  wholeShelfInk: read(.wholeShelfInk, false),
                  gradient: read(.gradient, .none), endTint: read(.endTint, .indigo),
                  cornerRadius: read(.cornerRadius, 16), border: read(.border, .automatic),
                  borderTint: read(.borderTint, .white), borderOpacity: read(.borderOpacity, 0.35))
    }

    fileprivate var normalized: Self {
        .init(material: material, tint: tint, intensity: intensity, opacity: opacity, frostAmount: frostAmount,
              iconTreatment: iconTreatment, enhancesLegibility: enhancesLegibility, materialOpacity: materialOpacity,
              iconTint: iconTint, iconOpacity: iconOpacity, monochrome: monochrome, wholeShelfInk: wholeShelfInk,
              gradient: gradient, endTint: endTint,
              cornerRadius: cornerRadius, border: border, borderTint: borderTint, borderOpacity: borderOpacity)
    }

    /// For direct colors we know the actual background. For transparent areas
    /// estimate the underlying page from the window theme, without screen access.
    public func automaticInk(darkSystem: Bool, opaque: Bool) -> ShelfIconTreatment {
        guard material == .color else { return darkSystem ? .lightInk : .darkInk }
        let backdrop = gradient == .none ? tint : tint.mixed(with: endTint, amount: 0.5)
        let effective = backdrop.mixed(with: darkSystem ? .black : .white, amount: opaque ? 0 : 1 - opacity)
        return effective.luminance < 0.179 ? .lightInk : .darkInk
    }
}

public struct ShelfAppearancePreset: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public var appearance: ShelfAppearance
    public var isCustom: Bool { id.hasPrefix("custom.") }

    public static let builtIns: [Self] = [
        .init(id: "frost", name: "原生雾面", appearance: .init(material: .frosted, tint: .init(red: 0.76, green: 0.81, blue: 0.88), intensity: 0)),
        .init(id: "clear", name: "柔光原色", appearance: .init(material: .liquid, tint: .init(red: 0.8, green: 0.92, blue: 1), intensity: 0)),
        .init(id: "apple-glass", name: "桌面水晶", appearance: .init(material: .appleGlass, tint: .init(red: 0.76, green: 0.91, blue: 1), intensity: 0)),
        .init(id: "quiet-glass", name: "静透", appearance: .init(material: .quietGlass, tint: .init(red: 0.20, green: 0.24, blue: 0.31), intensity: 0.11, frostAmount: 0.57, enhancesLegibility: true, wholeShelfInk: true)),
        .init(id: "smoke", name: "烟灰", appearance: .init(material: .translucent, tint: .init(red: 0.20, green: 0.24, blue: 0.31), intensity: 0.72, opacity: 0.84)),
        .init(id: "lagoon", name: "海盐蓝", appearance: .init(material: .liquid, tint: .init(red: 0.16, green: 0.59, blue: 0.86), intensity: 0.65)),
        .init(id: "jade", name: "青玉", appearance: .init(material: .frosted, tint: .init(red: 0.16, green: 0.67, blue: 0.50), intensity: 0.64)),
        .init(id: "apricot", name: "暖杏", appearance: .init(material: .translucent, tint: .init(red: 0.97, green: 0.56, blue: 0.32), intensity: 0.60, opacity: 0.64)),
        .init(id: "mono-glass", name: "统一黑白", appearance: .init(material: .quietGlass, tint: .init(red: 0.20, green: 0.24, blue: 0.31), intensity: 0.11, frostAmount: 0.57, enhancesLegibility: true, monochrome: true, wholeShelfInk: true)),
        .init(id: "midnight", name: "夜航", appearance: .init(material: .color, tint: .init(red: 0.06, green: 0.12, blue: 0.21), intensity: 0, opacity: 0.95, iconTreatment: .custom, iconTint: .init(red: 0.78, green: 0.99, blue: 0.93), monochrome: true, gradient: .horizontal, endTint: .init(red: 0.07, green: 0.32, blue: 0.34))),
        .init(id: "linen", name: "素纸", appearance: .init(material: .color, tint: .init(red: 0.99, green: 0.97, blue: 0.91), intensity: 0, opacity: 1, iconTreatment: .custom, iconTint: .init(red: 0.24, green: 0.17, blue: 0.12), monochrome: true, cornerRadius: 9)),
        .init(id: "dusk", name: "暮色", appearance: .init(material: .color, tint: .init(red: 0.16, green: 0.13, blue: 0.33), intensity: 0, opacity: 0.94, iconTreatment: .lightInk, gradient: .diagonal, endTint: .init(red: 0.54, green: 0.22, blue: 0.30), border: .custom, borderTint: .white, borderOpacity: 0.32))
    ]
}

/// A preset and its working variation are separate so changing a slider never overwrites a saved palette.
public struct ShelfAppearancePreferences: Codable, Equatable {
    public private(set) var selectedID: String
    public private(set) var appearance: ShelfAppearance
    public private(set) var customPresets: [ShelfAppearancePreset]
    public var presets: [ShelfAppearancePreset] { ShelfAppearancePreset.builtIns + customPresets }

    public init() {
        let initial = ShelfAppearancePreset.builtIns[0]
        selectedID = initial.id
        appearance = initial.appearance
        customPresets = []
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        var seen = Set<String>()
        for var preset in try fields.decode([ShelfAppearancePreset].self, forKey: .customPresets) {
            guard preset.isCustom, !preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  seen.insert(preset.id).inserted else { continue }
            preset.appearance = preset.appearance.normalized
            customPresets.append(preset)
        }
        if let id = try fields.decodeIfPresent(String.self, forKey: .selectedID),
           let selected = presets.first(where: { $0.id == id }) {
            selectedID = selected.id
            appearance = try fields.decodeIfPresent(ShelfAppearance.self, forKey: .appearance)?.normalized ?? selected.appearance
            // Adopt whole-shelf sampling only for untouched factory copies.
            // Build 26 had fixed white, builds 27–28 used per-item auto ink.
            if id == "quiet-glass", fields.contains(.appearance),
               let stored = try? fields.nestedContainer(keyedBy: ShelfAppearance.CodingKeys.self, forKey: .appearance),
               !stored.contains(.wholeShelfInk) {
                var previous = selected.appearance
                previous.wholeShelfInk = false
                if !stored.contains(.enhancesLegibility) {
                    previous.iconTreatment = .lightInk
                    previous.enhancesLegibility = false
                }
                if appearance == previous { appearance = selected.appearance }
            }
            // Only the untouched old factory preset follows the new optical tuning.
            // A saved copy, modified variation or explicitly selected 0% stays clear.
            if selected.id == "apple-glass", appearance.frostAmount == 0,
               try !fields.nestedContainer(keyedBy: ShelfAppearance.CodingKeys.self, forKey: .appearance).contains(.frostAmount) {
                var previousFactory = selected.appearance
                previousFactory.frostAmount = 0
                if appearance == previousFactory { appearance = selected.appearance }
            }
        }
    }

    public mutating func select(_ id: String) {
        guard let preset = presets.first(where: { $0.id == id }) else { return }
        selectedID = preset.id
        appearance = preset.appearance
    }

    public mutating func customize(_ value: ShelfAppearance) { appearance = value.normalized }

    public mutating func save(named name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !presets.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { return false }
        let id = "custom." + UUID().uuidString
        customPresets.append(.init(id: id, name: name, appearance: appearance))
        selectedID = id
        return true
    }

    public mutating func update(_ id: String) {
        guard selectedID == id, let index = customPresets.firstIndex(where: { $0.id == id }) else { return }
        customPresets[index].appearance = appearance
    }

    public mutating func delete(_ id: String) {
        guard let index = customPresets.firstIndex(where: { $0.id == id }) else { return }
        customPresets.remove(at: index)
        if selectedID == id { select(ShelfAppearancePreset.builtIns[0].id) }
    }
}
