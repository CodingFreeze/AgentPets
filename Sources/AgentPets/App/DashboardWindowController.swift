import AppKit
import SwiftUI

@MainActor
final class DashboardWindowController {
    private var window: NSWindow?
    private let model: DashboardModel

    init(model: DashboardModel) { self.model = model }

    func toggle() {
        guard let w = window, w.isVisible, !w.isMiniaturized else { show(); return }
        w.orderOut(nil)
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
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
