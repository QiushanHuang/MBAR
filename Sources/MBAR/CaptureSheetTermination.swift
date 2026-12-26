import AppKit
import SwiftUI

/// AppKit rejects Quit & Reopen before consulting the delegate if a sheet
/// blocks termination. Change only the sheet hosting this capture UI.
struct CaptureSheetTermination: NSViewRepresentable {
    let protectsEdits: Bool

    func makeNSView(context: Context) -> Anchor { Anchor(frame: .zero) }

    func updateNSView(_ view: Anchor, context: Context) {
        view.protectsEdits = protectsEdits
    }

    static func dismantleNSView(_ view: Anchor, coordinator: ()) { view.restore() }

    final class Anchor: NSView {
        private weak var owner: NSWindow?
        private var previous = true
        var protectsEdits = true { didSet { apply() } }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window, !(window is SettingsWindow) else { restore(); return }
            if owner !== window {
                restore()
                owner = window
                previous = window.preventsApplicationTerminationWhenModal
            }
            window.preventsApplicationTerminationWhenModal = protectsEdits
        }

        func restore() {
            owner?.preventsApplicationTerminationWhenModal = previous
            owner = nil
        }
    }
}
