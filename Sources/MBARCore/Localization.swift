import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    public static let preferenceKey = "MBARLanguage"

    public static func systemChoice(_ preferred: [String]) -> Self {
        for tag in preferred {
            switch tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first {
            case "zh": return .simplifiedChinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    public var resolved: Self {
        self == .system ? Self.systemChoice(Locale.preferredLanguages) : self
    }

    public var title: String {
        switch self {
        case .system: return L("language.system")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    public static func preference(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    // Resource scans also produce messages off the main thread. Cache the
    // resolved language, without consulting UserDefaults for every label.
    private final class Selection: @unchecked Sendable {
        private let lock = NSLock()
        private var value = AppLanguage.preference(in: .standard).resolved

        func read() -> AppLanguage { lock.withLock { value } }
        func set(_ selected: AppLanguage) { lock.withLock { value = selected } }
    }

    private static let selection = Selection()
    public static var current: Self { selection.read() }
    public static var locale: Locale { current == .english ? Locale(identifier: "en_US") : Locale(identifier: "zh_Hans_CN") }

    public func activate() { Self.selection.set(resolved) }

    private static func load(_ code: String) -> [String: String] {
        // The app ships native lproj directories. The command-line executable
        // and tests use SwiftPM's resource bundle, which can lowercase the tag.
        func table(_ bundle: Bundle) -> [String: String]? {
            guard let root = bundle.resourceURL else { return nil }
            for directory in [code, code.lowercased()] {
                let url = root.appendingPathComponent(directory + ".lproj/Localizable.strings")
                if let data = try? Data(contentsOf: url),
                   let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
                   values["language.title"] != nil { return values }
            }
            return nil
        }
        return table(.main) ?? table(.module) ?? [:]
    }
    private static let englishTable = load("en")
    private static let chineseTable = load("zh-Hans")

    public var catalog: [String: String] {
        resolved == .english ? Self.englishTable : Self.chineseTable
    }

    public func text(_ key: String, arguments: [String] = []) -> String {
        let format = catalog[key] ?? Self.englishTable[key] ?? key
        if arguments.isEmpty { return format }
        return String(format: format, arguments: arguments.map { $0 as NSString })
    }
}

public func L(_ key: String, _ arguments: Any...) -> String {
    AppLanguage.current.text(key, arguments: arguments.map { String(describing: $0) })
}

public extension ShelfAppearancePreset {
    // Keep names from saved user presets verbatim, even if they resemble
    // a built-in translation. Only a stable factory ID selects a translation.
    var displayName: String { isCustom ? name : L("preset." + id) }
    var reservedNames: [String] {
        isCustom ? [name] : [AppLanguage.english, .simplifiedChinese].map { $0.text("preset." + id) }
    }
}
