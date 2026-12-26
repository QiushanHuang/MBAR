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
            Text(L("override.shelfAppearanceFor0", name)).font(.headline).lineLimit(1)
            HStack(spacing: 8) {
                sample(dark: false)
                sample(dark: true)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text(L("override.iconColor"))
                    Picker(L("override.iconColor"), selection: $draft.mode) {
                        Text(L("override.preset")).tag(ShelfItemStyle.Mode.inherit)
                        Text(L("override.original")).tag(ShelfItemStyle.Mode.original)
                        Text(L("override.foreground")).tag(ShelfItemStyle.Mode.foreground)
                        Text(L("appearance.custom")).tag(ShelfItemStyle.Mode.custom)
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    .help(L("override.originalKeepsTheSourceColorsForeground"))
                }
                if draft.mode == .custom {
                    GridRow {
                        Text(L("appearance.custom"))
                        ShelfColorControl(label: L("override.iconTint"), tint: $draft.tint)
                    }
                }
                slider(L("override.opacity"), override: $draft.opacity, fallback: appearance.iconOpacity,
                       range: ShelfAppearance.iconOpacityRange, step: 0.01)
                slider(L("override.iconSize"), override: $draft.scale, fallback: globalScale,
                       range: ShelfIconScale.range, step: ShelfIconScale.step)
            }
            Text(L("override.theseOverridesTakePriorityOverPresets"))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(L("override.resetAll")) { draft = .init() }.disabled(draft.isInherited)
                Spacer()
                Button(L("common.cancel"), action: cancel).keyboardShortcut(.cancelAction)
                Button(L("override.apply")) { save(draft) }.keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: AppLanguage.current == .english ? 562 : 536)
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
            .accessibilityLabel(dark ? L("override.customColorsOnDark") : L("override.customColorsOnLight"))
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
                Button(L("override.reset")) { override.wrappedValue = nil }
                    .disabled(override.wrappedValue == nil)
                    .controlSize(.small)
                    .accessibilityLabel(L("override.useGlobal", label))
            }
        }
    }
}
