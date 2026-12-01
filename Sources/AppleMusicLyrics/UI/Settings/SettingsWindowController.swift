import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let state: AppUIState
    private var window: NSWindow?

    init(state: AppUIState) {
        self.state = state
    }

    func show() {
        if let window {
            window.title = L("偏好设置", "Settings")
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = SettingsView(state: state)
        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = L("偏好设置", "Settings")
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 580, height: 500))
        window.center()
        self.window = window

        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
