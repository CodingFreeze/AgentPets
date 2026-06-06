import SwiftUI
import AgentPetsCore

/// Legacy entry point kept for compatibility; renders via `AnimatedSpriteView`.
struct SpriteAnimationView: View {
    let state: AgentPetState

    var body: some View {
        AnimatedSpriteView(state: state)
    }
}
