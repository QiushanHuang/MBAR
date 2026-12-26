import AppKit
import MBARCore
import SwiftUI

struct ShelfColorControl: View {
    let label: String
    @Binding var tint: ShelfTint
    @State private var draft: String?
    @FocusState private var editing: Bool

    private static var colors: [(name: String, value: ShelfTint)] { [
        (L("color.white"), .white), (L("color.black"), .black), (L("color.graphite"), .init(red: 0.24, green: 0.27, blue: 0.33)),
        (L("color.teal"), .sea), (L("color.skyBlue"), .init(red: 0.18, green: 0.54, blue: 0.98)),
        (L("color.indigo"), .indigo), (L("color.violet"), .init(red: 0.67, green: 0.37, blue: 0.85)),
        (L("color.coral"), .init(red: 0.96, green: 0.37, blue: 0.39)), (L("color.amber"), .init(red: 1, green: 0.72, blue: 0.25))
    ] }

    private var invalid: Bool { draft.map { ShelfTint(hex: $0) == nil } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: AppLanguage.current == .english ? 4 : 7) {
                ColorPicker(L("color.choose", label), selection: Binding(get: { tint.color }, set: { value in
                    if let color = ShelfTint(color: value) { choose(color) }
                }), supportsOpacity: false)
                .labelsHidden().help(L("color.openTheSystemColorPicker"))
                TextField(L("color.hex", label), text: Binding(get: { draft ?? tint.hex }, set: { draft = String($0.prefix(32)) }))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.callout, design: .monospaced)).frame(width: 88)
                    .focused($editing).onSubmit(commit)
                    .onExitCommand { draft = nil; editing = false }
                    .onChange(of: editing) { _, active in
                        if !active, draft != nil { commit() }
                    }
                    .onChange(of: tint) { _, _ in draft = nil }
                    .help(L("color.enterRGBOrRRGGBBAndPress"))
                Spacer(minLength: 1)
                ForEach(Self.colors, id: \.name) { sample in
                    let selected = sample.value.hex == tint.hex
                    Button { choose(sample.value) } label: {
                        Circle().fill(sample.value.color)
                            .overlay(Circle().strokeBorder(.primary.opacity(0.19), lineWidth: 0.8))
                            .frame(width: 18, height: 18)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(sample.value.luminance < 0.179 ? Color.white : Color.black)
                                }
                            }
                            .frame(width: AppLanguage.current == .english ? 19 : 21, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label + L("punctuation.comma") + sample.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(sample.name + " · " + sample.value.hex)
                }
            }
            if invalid {
                Label(L("color.enterA3Or6Digit"), systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func choose(_ value: ShelfTint) {
        draft = nil
        editing = false
        tint = value
    }
    private func commit() {
        guard let draft, let color = ShelfTint(hex: draft) else { return }
        choose(color)
    }
}

/// Programmatic value updates only move the thumb. AppKit sends actions for user edits.
struct ShelfValueSlider: NSViewRepresentable {
    let label: String
    let range: ClosedRange<Double>
    let value: Double
    var keyboardStep: Double = 0.01
    var unit: String? = nil
    let changed: (Double) -> Void

    final class Coordinator: NSObject {
        var changed: ((Double) -> Void)?
        @objc func slide(_ sender: NSSlider) { changed?(sender.doubleValue) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSSlider {
        let slider = ShelfAdjustmentSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound,
                              target: context.coordinator, action: #selector(Coordinator.slide))
        slider.keyboardStep = keyboardStep
        slider.isContinuous = true
        slider.setAccessibilityLabel(label)
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return slider
    }
    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.changed = changed
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        (slider as? ShelfAdjustmentSlider)?.keyboardStep = keyboardStep
        if slider.doubleValue != value { slider.doubleValue = value }
        slider.setAccessibilityLabel(label)
        slider.setAccessibilityValueDescription(unit.map { value.formatted() + " " + $0 } ?? value.formatted(.percent))
    }
}

private final class ShelfAdjustmentSlider: NSSlider {
    var keyboardStep = 0.01
    override func keyDown(with event: NSEvent) {
        let direction: Double
        switch event.keyCode {
        case 123, 125: direction = -1
        case 124, 126: direction = 1
        default: super.keyDown(with: event); return
        }
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        guard flags.isEmpty else { super.keyDown(with: event); return }
        let step = event.modifierFlags.contains(.shift) ? keyboardStep >= 1 ? 4 : max(0.10, keyboardStep) : keyboardStep
        doubleValue = min(maxValue, max(minValue, doubleValue + direction * step))
        sendAction(action, to: target)
    }
}
