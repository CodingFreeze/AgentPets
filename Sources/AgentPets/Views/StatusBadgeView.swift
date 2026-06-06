import SwiftUI
import AgentPetsCore

struct StatusBadgeView: View {
    let state: AgentPetState

    var body: some View {
        Circle()
            .fill(state.visualStyle.glowRole.badgeColor)
            .frame(
                width: PetPanelMetrics.badgeDiameter,
                height: PetPanelMetrics.badgeDiameter
            )
            .overlay {
                Text(state.visualStyle.badgeSymbol)
                    .font(.system(size: 7, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
    }
}
