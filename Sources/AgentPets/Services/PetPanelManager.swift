import AppKit
import SwiftUI
import AgentPetsCore

@MainActor
final class PetPanelManager: NSObject, NSWindowDelegate {
    private let store: SessionStore
    private var panelsById: [String: NSPanel] = [:]
    private var idsByPanel: [ObjectIdentifier: String] = [:]
    private let petSize = NSSize(width: 112, height: 128)

    init(store: SessionStore) {
        self.store = store
    }

    func syncPanels() {
        let sessions = store.sessions
        let activeIds = Set(sessions.map(\.id))

        for id in Array(panelsById.keys) where !activeIds.contains(id) {
            if let panel = panelsById[id] {
                idsByPanel[ObjectIdentifier(panel)] = nil
                panel.close()
            }
            panelsById[id] = nil
        }

        for session in sessions {
            if let panel = panelsById[session.id] {
                panel.contentView = DraggableHostingView(rootView: PetView(session: session))
            } else {
                panelsById[session.id] = makePanel(for: session)
            }
        }
    }

    func lineUp(edge: LineupEdge = .right, spacing: Double = 12) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let positions = PetLineup.calculate(
            sessions: store.sessions,
            request: LineupRequest(edge: edge, spacing: spacing),
            visibleFrame: VisibleFrame(
                x: visible.origin.x,
                y: visible.origin.y,
                width: visible.width,
                height: visible.height
            ),
            petSize: PetSize(width: petSize.width, height: petSize.height)
        )

        for (id, position) in positions {
            _ = store.updatePosition(id: id, position: position)
            panelsById[id]?.setFrameOrigin(NSPoint(x: position.x, y: position.y))
        }
        syncPanels()
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? NSPanel,
              let id = idsByPanel[ObjectIdentifier(panel)] else {
            return
        }

        let origin = panel.frame.origin
        _ = store.updatePosition(id: id, position: PetPosition(x: origin.x, y: origin.y))
    }

    private func makePanel(for session: PetSession) -> NSPanel {
        let origin = session.position.map { NSPoint(x: $0.x, y: $0.y) } ?? defaultOrigin()
        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: petSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary
        ]
        panel.contentView = DraggableHostingView(rootView: PetView(session: session))
        panel.delegate = self
        idsByPanel[ObjectIdentifier(panel)] = session.id
        panel.orderFrontRegardless()
        return panel
    }

    private func defaultOrigin() -> NSPoint {
        guard let screen = NSScreen.main else { return NSPoint(x: 100, y: 100) }
        let frame = screen.visibleFrame
        let index = panelsById.count
        return NSPoint(
            x: frame.maxX - petSize.width - 16,
            y: frame.maxY - petSize.height - 16 - CGFloat(index) * (petSize.height + 12)
        )
    }
}

private final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool {
        true
    }
}
