import AppKit
import MBARCore
import SwiftUI

/// Clicking Apply changes only the presentation of this app's artwork. The
/// image picker can still cancel, save or undo its independent source choice.
struct ShelfItemStyleEditor: View {
    let name: String
    let image: NSImage?
    let appearance: ShelfAppearance
    let globalScale: Double
    let preserveOriginal: Bool
    @State var draft: ShelfItemStyle
    let cancel: () -> Void
    let save: (ShelfItemStyle) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(name) 的下拉栏外观").font(.headline).lineLimit(1)
            HStack(spacing: 8) {
                sample(dark: false)
                sample(dark: true)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text("图标配色")
                    Picker("图标配色", selection: $draft.mode) {
                        Text("随预设").tag(ShelfItemStyle.Mode.inherit)
                        Text("原图").tag(ShelfItemStyle.Mode.original)
                        Text("随前景").tag(ShelfItemStyle.Mode.foreground)
                        Text("自选色").tag(ShelfItemStyle.Mode.custom)
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    .help("原图保留来源颜色。随前景强制使用下拉栏的前景色。自选色只改变这个应用。")
                }
                if draft.mode == .custom {
                    GridRow {
                        Text("自选色")
                        ShelfColorControl(label: "图标颜色", tint: $draft.tint)
                    }
                }
                slider("不透明度", override: $draft.opacity, fallback: appearance.iconOpacity,
                       range: ShelfAppearance.iconOpacityRange, step: 0.01)
                slider("图标大小", override: $draft.scale, fallback: globalScale,
                       range: ShelfIconScale.range, step: ShelfIconScale.step)
            }
            Text("单独设置优先于外观预设。更换图标来源后仍会保留。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("全部跟随") { draft = .init() }.disabled(draft.isInherited)
                Spacer()
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                Button("应用") { save(draft) }.keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: 536)
    }

    private func sample(dark: Bool) -> some View {
        var theme = appearance
        // Show the same glyph on two plain pages so a fixed choice that fades
        // into either background is easy to spot.
        theme.material = .color
        theme.tint = dark ? .black : .white
        theme.gradient = .none
        theme.opacity = 1
        let size = ShelfMetrics.glyphSize(image?.size, scale: draft.scale ?? globalScale)
        return ShelfItemGlyph(image: image, appearance: theme, style: draft, preserveOriginal: preserveOriginal)
            .frame(width: min(210, size.width), height: min(54, size.height))
            .frame(maxWidth: .infinity, minHeight: 66)
            .background(dark ? Color(white: 0.11) : Color(white: 0.94), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(dark ? "深色背景单独配色" : "浅色背景单独配色")
    }

    private func slider(_ label: String, override: Binding<Double?>, fallback: Double,
                        range: ClosedRange<Double>, step: Double) -> some View {
        let current = override.wrappedValue ?? fallback
        return GridRow {
            Text(label)
            HStack(spacing: 8) {
                ShelfValueSlider(label: label, range: range, value: current, keyboardStep: step) { next in
                    override.wrappedValue = (next / step).rounded() * step
                }
                .frame(maxWidth: .infinity)
                Text(current.formatted(.percent)).font(.callout.monospacedDigit()).frame(width: 44, alignment: .trailing)
                Button("跟随") { override.wrappedValue = nil }
                    .disabled(override.wrappedValue == nil)
                    .controlSize(.small)
                    .accessibilityLabel(label + "跟随全局设置")
            }
        }
    }
}
