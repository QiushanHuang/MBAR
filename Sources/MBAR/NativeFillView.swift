import MBARCore
import SwiftUI

/// Explicit, sequential capture. Recheck each target before reading and again
/// before saving so a newer user choice always wins.
struct NativeFillView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var targets: [MenuItem] = []
    @State private var selected: Set<String> = []
    @State private var results: [String: String] = [:]
    @State private var active: String?
    @State private var task: Task<Void, Never>?
    @State private var notice: String?
    @State private var needsPermission = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("补全原生图标").font(.title2.bold())
            Text("按顺序读取所选应用的菜单栏图标，自动保存可用快照。已收纳的图标会逐个临时显示，读取后恢复隐藏。需要屏幕录制权限。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List(targets, id: \.id) { item in
                HStack {
                    Toggle(item.name, isOn: Binding(get: { selected.contains(item.id) }, set: { enabled in
                        if enabled { selected.insert(item.id) } else { selected.remove(item.id) }
                    })).toggleStyle(.checkbox)
                        .disabled(task != nil || results[item.id] == "已保存")
                    Spacer()
                    if active == item.id { ProgressView().controlSize(.small) }
                    if let result = results[item.id] {
                        Text(result).font(.caption).foregroundStyle(.secondary).lineLimit(2).help(result)
                    }
                }.padding(.vertical, 3)
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if needsPermission {
                    Button("屏幕录制设置") { ScreenCaptureAccess.shared.openSettings() }
                }
                Spacer()
                if let task {
                    Button("停止读取") { task.cancel() }.keyboardShortcut(.cancelAction)
                } else {
                    Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("读取并保存（\(selected.count)）") { start() }
                        .disabled(selected.isEmpty)
                        .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                }
            }
        }
        .padding(22).frame(width: 470, height: 414)
        .interactiveDismissDisabled(task != nil)
        .onAppear {
            targets = model.missingNativeItems
            selected = Set(targets.map(\.id))
        }
        .onDisappear { task?.cancel() }
    }

    private func canFill(_ item: MenuItem) -> Bool {
        model.missingNativeItems.contains {
            $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element)
        }
    }

    private func start() {
        guard task == nil else { return }
        notice = nil
        needsPermission = false
        task = Task { @MainActor in
            defer { active = nil; task = nil }
            var saved = 0
            let pending = targets.filter { selected.contains($0.id) }
            for item in pending {
                guard !Task.isCancelled else { notice = "已停止，本次保存 \(saved) 个图标。"; return }
                active = item.id
                results[item.id] = nil
                do {
                    guard canFill(item) else { throw NativeReadError.changed }
                    let preview = try await model.readNativePreview(item.bundle)
                    try Task.checkCancellation()
                    guard canFill(item) else { throw NativeReadError.changed }
                    try model.iconLibrary.saveNative(preview, mode: preview.prepared.mode, bundle: item.bundle)
                    results[item.id] = "已保存"
                    selected.remove(item.id)
                    saved += 1
                } catch is CancellationError {
                    notice = "已停止，本次保存 \(saved) 个图标。"
                    return
                } catch {
                    needsPermission = ScreenCaptureAccess.isPermissionDenied(error)
                    results[item.id] = needsPermission ? "需要屏幕录制权限" : error.localizedDescription
                    if needsPermission || error is NativeReadError {
                        notice = "已暂停，本次保存 \(saved) 个图标。"
                        return
                    }
                }
            }
            notice = "本次保存 \(saved) / \(pending.count) 个图标。"
        }
    }
}
