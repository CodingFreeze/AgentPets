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
        ZStack(alignment: .topTrailing) {
            AnimatedSpriteView(
                state: session.state,
                appearanceId: session.appearanceId,
                initialReaction: initialReaction
            )

            if session.state.visualStyle.emphasizesAttention {
                StatusBadgeView(state: session.state)
                    .offset(
                        x: PetPanelMetrics.badgeOffsetX,
                        y: PetPanelMetrics.badgeOffsetY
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
