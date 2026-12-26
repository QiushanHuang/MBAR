import MBARCore
import SwiftUI

struct ShelfLayoutSettings: View {
    @ObservedObject var model: AppModel
    @Binding var showsLayout: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("排列方式").font(.headline)
                    Spacer()
                    Text(model.shelfOrder.title).font(.callout).foregroundStyle(.secondary)
                    Button { showsLayout = true } label: {
                        Label("排序…", systemImage: "arrow.up.arrow.down")
                    }
                    .controlSize(.small)
                    .accessibilityLabel("下拉栏和系统菜单栏排序")
                }
                HStack(spacing: 10) {
                    ForEach(ShelfStyle.allCases, id: \.self) { style in
                        StyleChoice(style: style, selected: model.shelfStyle == style) { model.shelfStyle = style }
                    }
                }
                if model.shelfOrder == .system, let issue = model.layoutNotice {
                    Text(issue + " 当前按名称排列，可在“排序”中重新选择布局文件。")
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
                Text("显示位置")
                Picker("下拉栏位置", selection: $model.shelfPlacement) {
                    ForEach([ShelfPlacement.left, .anchor, .right], id: \.self) { Text($0.title).tag($0) }
                }
            }
            if model.shelfPlacement == .anchor {
                GridRow {
                    Text("展开方向")
                    Picker("入口下方展开方向", selection: $model.shelfAlignment) {
                        ForEach(ShelfAlignment.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.help("从 MBAR 入口展开。靠近屏幕边缘时，下拉栏会移入可见区域。")
                }
            }
            GridRow {
                Text("图标大小")
                HStack(spacing: 9) {
                    ShelfValueSlider(label: "图标大小", range: ShelfIconScale.range, value: model.shelfIconScale,
                                     keyboardStep: ShelfIconScale.step) { model.shelfIconScale = $0 }
                        .frame(maxWidth: .infinity)
                    Text(model.shelfIconScale.formatted(.percent))
                        .monospacedDigit().frame(width: 44, alignment: .trailing)
                    Button("还原") { model.shelfIconScale = 1 }.controlSize(.small)
                        .disabled(model.shelfIconScale == 1)
                        .accessibilityLabel("还原图标大小至 100%")
                }
            }
            GridRow {
                Text("项目间距")
                Picker("项目间距", selection: $model.shelfSpacing) {
                    Text("紧凑").tag(ShelfSpacing.compact)
                    Text("标准").tag(ShelfSpacing.standard)
                    Text("宽松").tag(ShelfSpacing.roomy)
                }.help("只改变 MBAR 下拉栏的间距，图标的可点击范围保持不变")
            }
            GridRow {
                Text("工具位置")
                Picker("锁定和设置按钮的位置", selection: $model.shelfToolsSide) {
                    Text("左侧").tag(ShelfToolsSide.left)
                    Text("右侧").tag(ShelfToolsSide.right)
                }
            }
        }
        .pickerStyle(.segmented).labelsHidden()
        .padding(15).settingsGroup()
    }

    private var behavior: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("菜单关闭后隐藏图标")
                Spacer()
                Picker("菜单关闭后隐藏图标的延时", selection: $model.menuRehideDelay) {
                    ForEach(MenuRehideDelay.allCases, id: \.self) { delay in
                        Text("\(delay.rawValue.formatted()) 秒").tag(delay)
                    }
                }
                .pickerStyle(.segmented).labelsHidden()
                .frame(maxWidth: 310)
                .help("只影响为打开原生菜单而临时显示的图标")
            }
            Divider()
            HStack(spacing: 5) {
                Toggle("显示锁定按钮", isOn: Binding(
                    get: { model.shelfLock.showsButton }, set: { model.setShowsShelfLock($0) }))
                    .help("锁定后，点按其他窗口时保持下拉栏打开。")
                Spacer()
                Toggle("刷新可见的原生图标", isOn: $model.shelfLiveIcons)
                InfoButton(label: "原生图标刷新说明", detail: "只在下拉栏打开时使用屏幕录制权限刷新可见图标。原生菜单关闭时会尝试更新刚操作的图标。快照只保留到下拉栏关闭。部分应用可显示网速、CPU 或电量等实时读数。手选和导入的图标优先。")
            }
            .toggleStyle(.switch).controlSize(.small)
            if model.shelfLiveIcons, let notice = model.shelfLiveNotice {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Label(notice, systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.shelfLivePermissionDenied {
                        Button("屏幕录制设置") { ScreenCaptureAccess.shared.openSettings() }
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
