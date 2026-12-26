import MBARCore
import SwiftUI

enum IconStudioTemplate: CaseIterable {
    case fill, spin, press, pulse, still, badge, vector, source

    var title: String {
        switch self {
        case .fill: return L("library.templateFill")
        case .spin: return L("library.templateSpin")
        case .press: return L("library.templatePress")
        case .pulse: return L("library.templatePulse")
        case .still: return L("library.templateStill")
        case .badge: return L("library.templateBadge")
        case .vector: return L("library.templateVector")
        case .source: return L("library.templateOriginal")
        }
    }

    var subject: String {
        switch self {
        case .fill: return L("library.cup")
        case .spin: return L("studio.fan")
        case .press: return L("studio.moon")
        case .pulse: return L("studio.heart")
        case .still: return L("library.leaf")
        case .badge: return L("library.bell")
        case .vector: return L("library.peaks")
        case .source: return L("studio.savedOriginal")
        }
    }

    func brief(subject: String, weight: IconRecipe.Weight, tint: ShelfTint?) -> String {
        let object = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let design: String
        switch self {
        case .fill: design = L("library.briefFill", object)
        case .spin: design = L("library.briefSpin", object)
        case .press: design = L("library.briefPress", object)
        case .pulse: design = L("library.briefPulse", object)
        case .still: design = L("library.briefStill", object)
        case .badge: design = L("library.briefBadge", object)
        case .vector: design = L("library.briefVector", object)
        case .source: design = L("library.briefOriginal")
        }
        let stroke: String
        switch weight {
        case .light: stroke = L("library.thin")
        case .regular: stroke = L("library.regular")
        case .bold: stroke = L("library.bold")
        }
        let ink = tint.map {
            self == .still || self == .source || self == .vector ? L("library.color", $0.hex) : L("library.colorOn", $0.hex)
        } ?? L("library.adaptive")
        return [design, stroke, ink].joined(separator: " ")
    }
}

struct IconStudioTemplateEditor: View {
    let hasSource: Bool
    let insert: (String) -> Void
    @State private var template = IconStudioTemplate.fill
    @State private var subject = IconStudioTemplate.fill.subject
    @State private var weight = IconRecipe.Weight.regular
    @State private var tint: ShelfTint?
    @Environment(\.dismiss) private var dismiss

    private var brief: String { template.brief(subject: subject, weight: weight, tint: tint) }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(L("library.templates")).font(.title3.bold())
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text(L("library.interaction"))
                    Picker(L("library.interaction"), selection: $template) {
                        ForEach(IconStudioTemplate.allCases, id: \.self) { option in
                            Text(option.title).tag(option).disabled(option == .source && !hasSource)
                        }
                    }
                    .labelsHidden().onChange(of: template) { from, to in
                        if subject == from.subject || subject.isEmpty { subject = to.subject }
                    }
                }
                GridRow {
                    Text(L("library.subject"))
                    TextField(L("library.subject"), text: template == .source ? .constant(template.subject) : $subject)
                        .textFieldStyle(.roundedBorder).disabled(template == .source)
                }
                GridRow {
                    Text(L("studio.weight"))
                    Picker(L("studio.weight"), selection: $weight) {
                        Text(L("studio.light")).tag(IconRecipe.Weight.light)
                        Text(L("studio.standard")).tag(IconRecipe.Weight.regular)
                        Text(L("studio.bold")).tag(IconRecipe.Weight.bold)
                    }.labelsHidden().pickerStyle(.segmented)
                }
                GridRow {
                    Text(L("studio.tint"))
                    HStack {
                        Toggle(L("library.customColor"), isOn: Binding(get: { tint != nil }, set: { tint = $0 ? .sea : nil }))
                        if let color = tint {
                            ColorPicker(L("library.customColor"), selection: Binding(get: { color.color }, set: {
                                if let value = ShelfTint(color: $0) { tint = value }
                            }), supportsOpacity: false).labelsHidden()
                            Text(color.hex).font(.callout.monospaced())
                        }
                    }
                }
            }
            Text(brief).font(.callout).textSelection(.enabled).lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 65, alignment: .leading)
                .padding(10).settingsGroup()
            if brief.count > 600 { Text(L("library.tooLong", brief.count)).font(.caption).foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("library.useBrief")) { insert(brief); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled((template != .source && subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) || brief.count > 600)
            }
        }
        .padding(18).frame(width: 420)
    }
}
