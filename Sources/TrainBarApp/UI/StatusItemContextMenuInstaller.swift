import AppKit
import SwiftUI

/// Installs a secondary-click recognizer on the status-item window. SwiftUI's
/// `MenuBarExtra` owns that window, so this small bridge keeps the normal
/// left-click popover while offering an explicit right-click menu.
@MainActor
struct StatusItemContextMenuInstaller: NSViewRepresentable {
    let settingsTitle: String
    let quitTitle: String
    let onSettings: () -> Void
    let onQuit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            settingsTitle: settingsTitle,
            quitTitle: quitTitle,
            onSettings: onSettings,
            onQuit: onQuit
        )
    }

    func makeNSView(context: Context) -> AttachmentView {
        let view = AttachmentView()
        view.onAttach = { [weak coordinator = context.coordinator] view in
            coordinator?.attach(from: view)
        }
        return view
    }

    func updateNSView(_ nsView: AttachmentView, context: Context) {
        context.coordinator.settingsTitle = settingsTitle
        context.coordinator.quitTitle = quitTitle
        context.coordinator.onSettings = onSettings
        context.coordinator.onQuit = onQuit
        context.coordinator.attach(from: nsView)
    }

    static func dismantleNSView(_ nsView: AttachmentView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class AttachmentView: NSView {
        var onAttach: ((AttachmentView) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onAttach?(self)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSGestureRecognizerDelegate {
        var settingsTitle: String
        var quitTitle: String
        var onSettings: () -> Void
        var onQuit: () -> Void

        private weak var targetView: NSView?
        private var recognizer: NSClickGestureRecognizer?

        init(
            settingsTitle: String,
            quitTitle: String,
            onSettings: @escaping () -> Void,
            onQuit: @escaping () -> Void
        ) {
            self.settingsTitle = settingsTitle
            self.quitTitle = quitTitle
            self.onSettings = onSettings
            self.onQuit = onQuit
        }

        func attach(from view: NSView) {
            guard let candidate = view.window?.contentView else { return }
            if targetView === candidate { return }
            detach()

            let click = NSClickGestureRecognizer(target: self, action: #selector(showMenu(_:)))
            click.buttonMask = 0x2
            click.delegate = self
            candidate.addGestureRecognizer(click)
            targetView = candidate
            recognizer = click
        }

        func detach() {
            if let recognizer { targetView?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            targetView = nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: NSGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer
        ) -> Bool {
            true
        }

        @objc private func showMenu(_ sender: NSClickGestureRecognizer) {
            guard sender.state == .ended, let view = sender.view else { return }
            let menu = NSMenu()

            let settings = NSMenuItem(
                title: settingsTitle,
                action: #selector(openSettings),
                keyEquivalent: ","
            )
            settings.target = self
            menu.addItem(settings)
            menu.addItem(.separator())

            let quit = NSMenuItem(
                title: quitTitle,
                action: #selector(quitApplication),
                keyEquivalent: "q"
            )
            quit.target = self
            menu.addItem(quit)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: view)
        }

        @objc private func openSettings() {
            onSettings()
        }

        @objc private func quitApplication() {
            onQuit()
        }
    }
}
