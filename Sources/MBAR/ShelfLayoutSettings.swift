import MBARCore
import SwiftUI

struct ShelfLayoutSettings: View {
    @ObservedObject var model: AppModel
    @Binding var showsLayout: Bool
    @State private var showsSpacing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(L("layout.layout")).font(.headline)
                    Spacer()
                    Text(model.shelfOrder.title).font(.callout).foregroundStyle(.secondary)
                    Button { showsLayout = true } label: {
                        Label(L("layout.reorder"), systemImage: "arrow.up.arrow.down")
                    }
                    .controlSize(.small)
                    .accessibilityLabel(L("layout.reorderTheShelfOrSystemMenu"))
                }
                HStack(spacing: 10) {
                    ForEach(ShelfStyle.allCases, id: \.self) { style in
                        StyleChoice(style: style, selected: model.shelfStyle == style) { model.shelfStyle = style }
                    }
                }
                if model.shelfOrder == .system, let issue = model.layoutNotice {
                    Text(issue + L("layout.sortedByNameForNowChoose"))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                layout
                behavior
            }
            .padding(.horizontal, 22).padding(.vertical, 16)
        }
    }

    private var layout: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 12) {
            GridRow {
                Text(L("layout.position"))
                Picker(L("menu.shelfPosition"), selection: $model.shelfPlacement) {
                    ForEach([ShelfPlacement.left, .anchor, .right], id: \.self) { Text($0.title).tag($0) }
                }
            }
            if model.shelfPlacement == .anchor {
                GridRow {
                    Text(L("layout.expand"))
                    Picker(L("menu.expandBelowArrow"), selection: $model.shelfAlignment) {
                        ForEach(ShelfAlignment.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.help(L("layout.expandFromTheMBARArrowThe"))
                }
            }
            GridRow {
                Text(L("override.iconSize"))
                HStack(spacing: 9) {
                    ShelfValueSlider(label: L("override.iconSize"), range: ShelfIconScale.range, value: model.shelfIconScale,
                                     keyboardStep: ShelfIconScale.step) { model.shelfIconScale = $0 }
                        .frame(maxWidth: .infinity)
                    Text(model.shelfIconScale.formatted(.percent))
                        .monospacedDigit().frame(width: 44, alignment: .trailing)
                    Button(L("layout.reset")) { model.shelfIconScale = 1 }.controlSize(.small)
                        .disabled(model.shelfIconScale == 1)
                        .accessibilityLabel(L("layout.resetIconSize"))
                }
            }
            GridRow {
                Text(L("layout.spacing"))
                HStack(spacing: 10) {
                    HStack(spacing: model.shelfSpacing.points) {
                        ForEach(["cloud.fill", "cup.and.saucer", "fanblades", "moon.stars.fill"], id: \.self) { symbol in
                            Image(systemName: symbol).frame(width: 20, height: 23)
                        }
                    }.foregroundStyle(Color.mbarAccent).accessibilityHidden(true)
                    Text(L("spacing.points", model.shelfSpacing.value)).monospacedDigit().foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button { showsSpacing = true } label: {
                        Label(L("spacing.edit"), systemImage: "arrow.left.and.right")
                    }
                    .controlSize(.small).fixedSize()
                    .accessibilityLabel(L("spacing.title"))
                    .sheet(isPresented: $showsSpacing) { IconSpacingEditor(model: model) }
                }
            }
            GridRow {
                Text(L("layout.tools"))
                Picker(L("layout.lockAndSettingsPosition"), selection: $model.shelfToolsSide) {
                    Text(L("layout.left")).tag(ShelfToolsSide.left)
                    Text(L("layout.right")).tag(ShelfToolsSide.right)
                }
            }
        }
        .pickerStyle(.segmented).labelsHidden()
        .padding(15).settingsGroup()
    }

    private var behavior: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("layout.hideAfterMenuCloses"))
                Spacer()
                Picker(L("layout.delayBeforeHidingAfterAMenu"), selection: $model.menuRehideDelay) {
                    ForEach(MenuRehideDelay.allCases, id: \.self) { delay in
                        Text(L("studio.seconds", delay.rawValue.formatted(.number.locale(AppLanguage.locale)))).tag(delay)
                    }
                }
                .pickerStyle(.segmented).labelsHidden()
                .frame(maxWidth: 310)
                .help(L("layout.appliesOnlyToIconsTemporarilyRevealed"))
            }
            Divider()
            HStack(spacing: 5) {
                Toggle(L("layout.showLockButton"), isOn: Binding(
                    get: { model.shelfLock.showsButton }, set: { model.setShowsShelfLock($0) }))
                    .help(L("layout.keepTheShelfOpenWhenYou"))
                Spacer()
                Toggle(L("layout.refreshVisibleNativeIcons"), isOn: $model.shelfLiveIcons)
                InfoButton(label: L("layout.aboutNativeRefresh"), detail: L("layout.whileTheShelfIsOpenMBAR"))
            }
            .toggleStyle(.switch).controlSize(.small)
            if model.shelfLiveIcons, let notice = model.shelfLiveNotice {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Label(notice, systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.shelfLivePermissionDenied {
                        Button(L("batch.screenRecordingSettings")) { ScreenCaptureAccess.shared.openSettings() }
                            .controlSize(.small).fixedSize()
                    }
                }
            }
        }
        .padding(15).settingsGroup()
    }
}

private struct StyleChoice: View {
    let style: ShelfStyle
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 6) {
                drawing.frame(height: 30).foregroundStyle(selected ? Color.mbarAccent : Color.secondary)
                Text(style.title).fontWeight(selected ? .medium : .regular)
            }
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background {
                // Keep the fill and the inset stroke on the same contour.
                // One point is pixel-aligned on both 1x and 2x displays.
                RoundedRectangle(cornerRadius: 11, style: .circular)
                    .fill(selected ? Color.mbarAccent.opacity(0.09) : Color(nsColor: .controlBackgroundColor).opacity(0.62))
                    .strokeBorder(selected ? Color.mbarAccent : Color.primary.opacity(0.08), lineWidth: 1)
            }
            .overlay(alignment: .topTrailing) {
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mbarAccent).padding(7) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var drawing: some View {
        let dot = RoundedRectangle(cornerRadius: 2).frame(width: 7, height: 7)
        switch style {
        case .strip:
            HStack(spacing: 4) { ForEach(0..<5, id: \.self) { _ in dot } }
                .padding(5).background(.foreground.opacity(0.12), in: Capsule())
        case .grid:
            VStack(spacing: 5) {
                ForEach(0..<2, id: \.self) { _ in
                    HStack(spacing: 6) { ForEach(0..<3, id: \.self) { _ in dot } }
                }
            }
        case .list:
            VStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 5) { dot; Capsule().frame(width: 28, height: 3).opacity(0.68) }
                }
            }
        }
    }
}
