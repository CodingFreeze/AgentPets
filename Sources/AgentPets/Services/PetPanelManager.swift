import AppKit
import SwiftUI
import AgentPetsCore

@MainActor
final class PetPanelManager: NSObject, NSWindowDelegate {
    private let store: SessionStore
    private var panelsById: [String: NSPanel] = [:]
    private var idsByPanel: [ObjectIdentifier: String] = [:]
    private let petSize = NSSize(
        width: PetPanelMetrics.panelWidth,
        height: PetPanelMetrics.panelHeight
    )
    private let lineupSpacing: Double = 12
    private var snapWorkItemsByPanel: [ObjectIdentifier: DispatchWorkItem] = [:]
    private var transitionTracker = PetStateTransitionTracker()

    init(store: SessionStore) {
        self.store = store
    }

    func syncPanels() {
        let sessions = store.sessions
        let activeIds = Set(sessions.map(\.id))
        let displayTransitions = transitionTracker.transitions(for: sessions)
        let reactionsById = Dictionary(
            uniqueKeysWithValues: displayTransitions.map { ($0.petId, $0.initialReaction) }
        )

        for id in Array(panelsById.keys) where !activeIds.contains(id) {
            if let panel = panelsById[id] {
                idsByPanel[ObjectIdentifier(panel)] = nil
                panel.close()
            }
            panelsById[id] = nil
        }

        for session in sessions {
            let initialReaction = reactionsById[session.id] ?? .none
            let rootView = PetView(session: session, initialReaction: initialReaction)
            if let panel = panelsById[session.id] {
                panel.contentView = DraggableHostingView(rootView: rootView)
            } else {
                panelsById[session.id] = makePanel(for: session, initialReaction: initialReaction)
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
        _ = store.updatePosition(id: id, position: PetPosition(x: origin.x, y: origin.y), persist: false)
        scheduleSnapToEdge(for: panel, id: id)
    }

    private func makePanel(for session: PetSession, initialReaction: PetReaction = .none) -> NSPanel {
        let origin = validatedOrigin(for: session) ?? defaultOrigin()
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
        panel.contentView = DraggableHostingView(rootView: PetView(session: session, initialReaction: initialReaction))
        panel.delegate = self
        idsByPanel[ObjectIdentifier(panel)] = session.id
        panel.orderFrontRegardless()
        return panel
    }

    private func validatedOrigin(for session: PetSession) -> NSPoint? {
        guard let position = session.position else { return nil }
        let origin = NSPoint(x: position.x, y: position.y)
        let frame = NSRect(origin: origin, size: petSize)
        guard isVisibleEnough(frame) else { return nil }
        return origin
    }

    private func defaultOrigin() -> NSPoint {
        guard let screen = NSScreen.main else { return NSPoint(x: 100, y: 100) }
        let index = panelsById.count
        let placeholders = (0...index).map { PetSession(id: "spawn-\($0)", name: "") }
        let positions = PetLineup.calculate(
            sessions: placeholders,
            request: LineupRequest(edge: .right, spacing: lineupSpacing),
            visibleFrame: visibleFrame(for: screen),
            petSize: PetSize(width: petSize.width, height: petSize.height)
        )
        guard let position = positions["spawn-\(index)"] else {
            return NSPoint(x: 100, y: 100)
        }
        return NSPoint(x: position.x, y: position.y)
    }

    private func scheduleSnapToEdge(for panel: NSPanel, id: String) {
        let key = ObjectIdentifier(panel)
        snapWorkItemsByPanel[key]?.cancel()

        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.snapPanelToEdge(panel, id: id)
            self.snapWorkItemsByPanel[key] = nil
        }
        snapWorkItemsByPanel[key] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func snapPanelToEdge(_ panel: NSPanel, id: String) {
        guard let screen = panel.screen ?? nearestScreen(to: panel.frame) ?? NSScreen.main else { return }

        let origin = panel.frame.origin
        let snapped = PetSnap.snapToEdge(
            position: PetPosition(x: origin.x, y: origin.y),
            visibleFrame: visibleFrame(for: screen),
            petSize: PetSize(width: petSize.width, height: petSize.height)
        )

        guard snapped.x != origin.x || snapped.y != origin.y else {
            _ = store.updatePosition(id: id, position: PetPosition(x: origin.x, y: origin.y), persist: true)
            return
        }

        panel.setFrameOrigin(NSPoint(x: snapped.x, y: snapped.y))
        _ = store.updatePosition(id: id, position: snapped)
    }

    private func visibleFrame(for screen: NSScreen) -> VisibleFrame {
        let frame = screen.visibleFrame
        return VisibleFrame(
            x: frame.origin.x,
            y: frame.origin.y,
            width: frame.width,
            height: frame.height
        )
    }

    private func isVisibleEnough(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { screen in
            let intersection = frame.intersection(screen.visibleFrame)
            guard !intersection.isNull else { return false }
            return intersection.width >= min(24, frame.width) &&
                intersection.height >= min(24, frame.height)
        }
    }

    private func nearestScreen(to frame: NSRect) -> NSScreen? {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.min { lhs, rhs in
            distanceSquared(from: center, to: lhs.visibleFrame) <
                distanceSquared(from: center, to: rhs.visibleFrame)
        }
    }

    private func distanceSquared(from point: NSPoint, to rect: NSRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }
}

private final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool {
        true
    }
}
