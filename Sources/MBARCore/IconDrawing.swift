import CoreGraphics
import Foundation

/// A single state's draft. Editing the top layer never flattens the source
/// inside a recipe or changes the inactive state's artwork.
public struct IconDrawing: Sendable {
    public enum Layer: Sendable { case artwork, overlay }
    public enum Tool: CaseIterable, Sendable {
        case pen, line, rectangle, ellipse, dot, star, heart, sparkle, bolt, check
        public var isStamp: Bool {
            switch self {
            case .pen, .line, .rectangle, .ellipse: return false
            default: return true
            }
        }
    }

    private struct Frame: Equatable, Sendable {
        var artwork: String
        var overlay: String?
        var overlayColor: String?
    }

    private let original: IconRecipe
    private let active: Bool
    private var frame: Frame
    private var past: [Frame] = []
    private var future: [Frame] = []

    public init(recipe: IconRecipe, active: Bool) {
        self.active = active
        original = recipe
        let overlay = active ? recipe.onOverlay : recipe.offOverlay
        let color = active ? recipe.onOverlayColor : recipe.offOverlayColor
        frame = Frame(artwork: active ? recipe.on : recipe.off, overlay: overlay,
                      overlayColor: overlay == nil ? "#F04D68" : color)
    }

    public var recipe: IconRecipe {
        var value = original
        let color = frame.overlay == nil ? nil : frame.overlayColor
        if active {
            value.on = frame.artwork
            value.onOverlay = frame.overlay
            value.onOverlayColor = color
        } else {
            value.off = frame.artwork
            value.offOverlay = frame.overlay
            value.offOverlayColor = color
        }
        return value
    }

    public var artwork: String { frame.artwork }
    public var overlayColor: String? { frame.overlayColor }
    public func path(in layer: Layer) -> String? {
        if layer == .overlay { return frame.overlay }
        return artwork.hasPrefix("draw:") ? artwork : nil
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func undo() {
        guard let prior = past.popLast() else { return }
        future.append(frame)
        frame = prior
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(frame)
        frame = next
    }

    private mutating func commit(_ next: Frame) {
        guard next != frame else { return }
        if past.count >= 64 { past.removeFirst() }
        past.append(frame)
        future.removeAll(keepingCapacity: true)
        frame = next
    }

    public mutating func setOverlayColor(_ value: String?) {
        var next = frame
        next.overlayColor = value
        commit(next)
    }

    public mutating func replace(_ path: String?, in layer: Layer) throws {
        if let path { _ = try IconRecipe.paths(path) }
        var next = frame
        if layer == .overlay {
            next.overlay = path
        } else {
            let fallback = active ? original.on : original.off
            next.artwork = path ?? (fallback.hasPrefix("draw:") ? "" : fallback)
        }
        commit(next)
    }

    public mutating func append(_ mark: String, in layer: Layer) throws {
        let prefix = path(in: layer).map { $0 + "|" } ?? "draw:"
        do { try replace(prefix + mark, in: layer) }
        catch { throw IconRecipe.Invalid(L("canvas.limit")) }
    }

    /// Keep absolute coordinates portable and compact. A freehand curve fits
    /// into a single 256-token path even after a long trackpad gesture.
    public static func mark(tool: Tool, points: [CGPoint], size: CGFloat = 8, filled: Bool = false) -> String? {
        guard let start = points.first, let end = points.last, size.isFinite,
              points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        func coordinate(_ n: CGFloat) -> String {
            let q = Int((min(24, max(0, n)) * 4).rounded())
            return String(q / 4) + ["", ".25", ".5", ".75"][q % 4]
        }
        func xy(_ point: CGPoint) -> String { coordinate(point.x) + " " + coordinate(point.y) }

        if tool == .pen {
            var samples = [start]
            for point in points.dropFirst() {
                guard let last = samples.last, hypot(point.x - last.x, point.y - last.y) >= 0.6 else { continue }
                // Keep corners and reversals, drop redundant samples along a
                // steady stroke so the path budget is available for detail.
                if samples.count >= 2 {
                    let prior = samples[samples.count - 2]
                    let dx = point.x - prior.x, dy = point.y - prior.y
                    let x = last.x - prior.x, y = last.y - prior.y
                    let length = hypot(dx, dy)
                    let projection = x * dx + y * dy
                    if projection > 0, projection < length * length, abs(x * dy - y * dx) < 0.16 * length {
                        samples.removeLast()
                    }
                }
                samples.append(point)
            }
            if samples.count == 1 { return mark(tool: .dot, points: [start], size: 2) }
            if samples.count > 50 { samples = (0..<50).map { samples[$0 * (samples.count - 1) / 49] } }
            var commands = ["stroke M " + xy(start)]
            for i in 1..<(samples.count - 1) {
                let a = samples[i], b = samples[i + 1]
                commands.append("Q " + xy(a) + " " + xy(CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)))
            }
            commands.append("L " + xy(samples.last ?? end))
            return commands.joined(separator: " ")
        }
        if tool == .line {
            guard hypot(end.x - start.x, end.y - start.y) >= 0.6 else { return nil }
            return "stroke M " + xy(start) + " L " + xy(end)
        }

        let box: CGRect
        if tool.isStamp {
            let r = min(10, max(1, size / 2))
            let x = min(24 - r, max(r, end.x)), y = min(24 - r, max(r, end.y))
            box = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
        } else {
            guard abs(end.x - start.x) >= 0.6, abs(end.y - start.y) >= 0.6 else { return nil }
            box = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                         width: abs(end.x - start.x), height: abs(end.y - start.y))
        }
        func p(_ x: CGFloat, _ y: CGFloat) -> String {
            xy(CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height))
        }
        let paint = tool.isStamp || filled ? "fill" : "stroke"
        switch tool {
        case .rectangle:
            return "\(paint) M \(p(0,0)) L \(p(1,0)) L \(p(1,1)) L \(p(0,1)) Z"
        case .ellipse, .dot:
            return "\(paint) M \(p(0.5,0)) C \(p(0.78,0)) \(p(1,0.22)) \(p(1,0.5)) " +
                "C \(p(1,0.78)) \(p(0.78,1)) \(p(0.5,1)) C \(p(0.22,1)) \(p(0,0.78)) \(p(0,0.5)) " +
                "C \(p(0,0.22)) \(p(0.22,0)) \(p(0.5,0)) Z"
        case .star:
            return "fill M \(p(0.5,0)) L \(p(0.65,0.32)) L \(p(1,0.37)) L \(p(0.75,0.62)) " +
                "L \(p(0.8,1)) L \(p(0.5,0.82)) L \(p(0.2,1)) L \(p(0.25,0.62)) L \(p(0,0.37)) L \(p(0.35,0.32)) Z"
        case .heart:
            return "fill M \(p(0.5,1)) C \(p(0,0.62)) \(p(0,0.46)) \(p(0,0.28)) " +
                "C \(p(0,0)) \(p(0.33,0)) \(p(0.5,0.2)) C \(p(0.67,0)) \(p(1,0)) \(p(1,0.28)) " +
                "C \(p(1,0.46)) \(p(1,0.62)) \(p(0.5,1)) Z"
        case .sparkle:
            return "fill M \(p(0.5,0)) Q \(p(0.57,0.43)) \(p(1,0.5)) Q \(p(0.57,0.57)) \(p(0.5,1)) " +
                "Q \(p(0.43,0.57)) \(p(0,0.5)) Q \(p(0.43,0.43)) \(p(0.5,0)) Z"
        case .bolt:
            return "fill M \(p(0.65,0)) L \(p(0.03,0.58)) L \(p(0.42,0.58)) L \(p(0.3,1)) L \(p(0.97,0.38)) L \(p(0.58,0.38)) Z"
        case .check:
            return "stroke M \(p(0.12,0.5)) L \(p(0.38,0.79)) L \(p(0.88,0.18))"
        default: return nil
        }
    }
}
