import SwiftUI
import AgentPetsCore

struct PetView: View {
    let session: PetSession
    let initialReaction: PetReaction

    init(session: PetSession, initialReaction: PetReaction = .none) {
        self.session = session
        self.initialReaction = initialReaction
    }

    var body: some View {
        // Center the sprite in the (larger, transparent) panel so motion and
        // reaction transforms have equal headroom on every side. The badge is
        // offset to the sprite's top-right corner relative to that center.
        ZStack {
            AnimatedSpriteView(
                state: session.state,
                appearanceId: session.appearanceId,
                initialReaction: initialReaction
            )

            if session.state.visualStyle.emphasizesAttention {
                StatusBadgeView(state: session.state)
                    .offset(
                        x: PetPanelMetrics.spriteWidth / 2 + PetPanelMetrics.badgeOffsetX,
                        y: -PetPanelMetrics.spriteHeight / 2 + PetPanelMetrics.badgeOffsetY
                    )
            }
        }
        .frame(
            width: PetPanelMetrics.panelWidth,
            height: PetPanelMetrics.panelHeight
        )
        .help(PetSessionDisplayDetails.hoverText(for: session))
    }
}
