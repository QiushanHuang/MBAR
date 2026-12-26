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
    @State private var completed = Set<String>()
    @State private var active: String?
    @State private var task: Task<Void, Never>?
    @State private var notice: String?
    @StateObject private var captureGuide = CaptureGuideSession()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("batch.captureMissingIcons")).font(.title2.bold())
            Text(L("batch.capturesSelectedIconsOneAtA"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List(targets, id: \.id) { item in
                HStack {
                    Toggle(item.name, isOn: Binding(get: { selected.contains(item.id) }, set: { enabled in
                        if enabled { selected.insert(item.id) } else { selected.remove(item.id) }
                    })).toggleStyle(.checkbox)
                        .disabled(task != nil || completed.contains(item.id))
                    Spacer()
                    if active == item.id { ProgressView().controlSize(.small) }
                    if let result = results[item.id] {
                        Text(result).font(.caption).foregroundStyle(.secondary).lineLimit(2).help(result)
                    }
                }.padding(.vertical, 3)
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true) }
            if captureGuide.required, let target = PermissionTarget.current {
                PermissionFileCard(pane: .screenCapture, target: target, compact: true)
            }
            HStack {
                if captureGuide.required {
                    Button(L("recording.showGuide"), action: captureGuide.reopen)
                }
                Spacer()
                if let task {
                    Button(L("batch.stopCapture")) { task.cancel() }.keyboardShortcut(.cancelAction)
                } else {
                    Button(L("common.close")) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(L("batch.captureSave0", selected.count)) { start() }
                        .disabled(selected.isEmpty)
                        .buttonStyle(.borderedProminent).tint(Color.mbarAccent)
                }
            }
        }
        .padding(22).frame(width: AppLanguage.current == .english ? 548 : 470, height: 414)
        .interactiveDismissDisabled(task != nil)
        // Completed entries have already been saved. Waiting for screen
        // access must not prevent macOS from relaunching this application.
        .background(CaptureSheetTermination(protectsEdits: false).frame(width: 0, height: 0))
        .onAppear {
            targets = model.missingNativeItems
            selected = Set(targets.map(\.id))
        }
        .onDisappear {
            task?.cancel()
            captureGuide.finish()
        }
    }

    private func canFill(_ item: MenuItem) -> Bool {
        model.missingNativeItems.contains {
            $0.id == item.id && $0.pid == item.pid && CFEqual($0.element, item.element)
        }
    }

    private func start() {
        guard task == nil else { return }
        notice = nil
        task = Task { @MainActor in
            defer { active = nil; task = nil }
            var saved = 0
            let pending = targets.filter { selected.contains($0.id) }
            for item in pending {
                guard !Task.isCancelled else { notice = L("batch.stoppedIconsSaved0", saved); return }
                active = item.id
                results[item.id] = nil
                do {
                    guard canFill(item) else { throw NativeReadError.changed }
                    let preview = try await model.readNativePreview(item.bundle, intent: .batch)
                    try Task.checkCancellation()
                    captureGuide.finish()
                    guard canFill(item) else { throw NativeReadError.changed }
                    try model.iconLibrary.saveNative(preview, mode: preview.prepared.mode, bundle: item.bundle)
                    completed.insert(item.id)
                    results[item.id] = L("common.saved")
                    selected.remove(item.id)
                    saved += 1
                } catch is CancellationError {
                    notice = L("batch.stoppedIconsSaved0", saved)
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    let needsPermission = captureGuide.report(error)
                    results[item.id] = needsPermission ? L("batch.screenRecordingPermissionRequired") : error.localizedDescription
                    if needsPermission || error is NativeReadError {
                        notice = L("batch.pausedIconsSaved0", saved)
                        return
                    }
                }
            }
            notice = L("batch.saved0Of1Icons", saved, pending.count)
        }
    }
}
