import AppKit
import SwiftUI

@MainActor
final class DashboardWindowController {
    private var window: NSWindow?
    private let model: DashboardModel

    init(model: DashboardModel) { self.model = model }

    func toggle() {
        if let w = window, w.isVisible { w.orderOut(nil); return }
        show()
    }

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: DashboardView(model: model))
            let w = NSWindow(contentViewController: host)
            w.title = "Agent Pets"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: 820, height: 540))
            w.center()
            w.isReleasedWhenClosed = false
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
