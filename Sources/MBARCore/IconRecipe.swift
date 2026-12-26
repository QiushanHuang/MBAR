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

    public init(off: String = "source", on: String = "source", offColor: String? = nil, onColor: String? = nil,
                state: State = .still, weight: Weight = .regular, motion: Motion = .none,
                trigger: Trigger = .hover, seconds: Double = 1.6) {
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
        guard version == 1 else { throw Invalid("仅支持版本 1 的图标方案。") }
        guard state != .keepAwake || bundle == Self.awakeBundle else { throw Invalid("防休眠状态仅适用于 KeepingYouAwake。") }
        guard seconds.isFinite && (0.5...8).contains(seconds) else { throw Invalid("动效周期需在 0.5 到 8 秒之间。") }
        guard motion == .none || trigger != .active || state != .still else { throw Invalid("静态图标没有开启状态，请改用悬停或持续播放。") }
        for code in [offColor, onColor].compactMap({ $0 }) {
            guard ShelfTint(hex: code) != nil else { throw Invalid("颜色请用 #RGB 或 #RRGGBB。") }
        }
        for name in [off, on] {
            if name.hasPrefix("draw:") { _ = try Self.paths(name); continue }
            guard !name.isEmpty, name.utf8.count <= 96,
                  name.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 46 }),
                  !name.contains("..") else { throw Invalid("请使用系统符号名、source 或 draw: 路径。") }
        }
    }
    public static func parse(_ input: String, bundle: String) throws -> Self {
        guard input.utf8.count <= 16384 else { throw Invalid("图标方案不能超过 16 KB。") }
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fence = String(repeating: "\u{60}", count: 3)
        if text.hasPrefix(fence), text.hasSuffix(fence), let start = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: start)...].dropLast(3))
        }
        let data = Data(text.utf8)
        let allowed: Set<String> = ["version","off","on","offColor","onColor","state","weight","motion","trigger","seconds"]
        guard let fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(fields.keys).isSubset(of: allowed),
              let value = try? JSONDecoder().decode(Self.self, from: data) else {
            throw Invalid("方案格式不正确。请粘贴完整的 MBAR 图标 JSON，勿附解释或其他字段。")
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
        let bad = Invalid("路径需在 24 × 24 画布内，以 stroke M 或 fill M 开头，坐标和指令用空格分隔。")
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
        let source = original ? "可用 source 引用 MBAR 中已保存的图标，不需要提供原文件。" : "暂时没有来源图，不要使用 source。"
        let stateNote = bundle == Self.awakeBundle
            ? "目标为 KeepingYouAwake，可用 keepAwake 跟随防休眠。off 空杯，on 实心杯，读数未知由应用处理。"
            : "不能使用 keepAwake。toggle 只记录 MBAR 内的左键操作，不代表外部程序的真实状态。"
        return """
        你是 MBAR 的 macOS 菜单栏图标设计师。按我的描述生成一套可导入的图标。只返回一个版本 1 的 JSON 对象，勿附说明。
        设计要求：\(String(brief.prefix(600)))
        \(source) \(stateNote)
        保持轮廓、光学中心和留白一致。在 18 pt 的深浅底上都要可辨。可用空心与实心区分状态，避免只靠颜色。
        off 和 on 各为一个字符串，可用 macOS SF Symbols 名称或原创矢量路径。路径以 draw: 开头，画布 24×24、原点左上、留白 2。每层以 stroke M 或 fill M 开头，层间用 |，只允许绝对 M L Q C Z，所有指令和坐标用空格分隔。示例 draw:stroke M 3 12 L 12 3 L 21 12 L 12 21 Z
        state: still/hover/press/toggle/keepAwake。weight: light/regular/bold。motion: none/spin/pulse/bob/swing。trigger: hover/always/active。seconds: 0.5 到 8。still 不配 active。可选 offColor、onColor 使用 #RRGGBB，省略时自动适应配色。禁止输出脚本、链接和文件路径。
        参照以下当前方案修改，保留未要求修改的交互：
        \(json)
        """
    }
}
