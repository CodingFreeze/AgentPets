import AppKit

@MainActor
final class MenuBarController {
    private let item: NSStatusItem
    private let onClick: () -> Void

    init(onClick: @escaping () -> Void) {
        self.onClick = onClick
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🐾"
        item.button?.target = self
        item.button?.action = #selector(clicked)
    }

    @objc private func clicked() { onClick() }
}
