import SwiftUI
import AgentPetsCore

struct PetMotionModifier: ViewModifier {
    let state: AgentPetState
    let elapsed: TimeInterval
    let reaction: PetReaction
    let reactionElapsed: TimeInterval?
    let reactionScaleLimit: Double?

    func body(content: Content) -> some View {
        let profile = PetMotionProfile.profile(for: state)
        let bobX = profile.driftOffsetX(at: elapsed)
        let bobY = profile.bobOffsetY(at: elapsed, for: state)
        let progress = reactionElapsed.flatMap { reaction.progress(elapsedSinceTrigger: $0) }
        let scale = reaction.scaleMultiplier(at: progress ?? 0, constrainedTo: reactionScaleLimit)
        let reactionX = reaction.offsetX(at: progress ?? 0)
        let reactionY = reaction.offsetY(at: progress ?? 0)

        content
            .scaleEffect(scale)
            .offset(x: bobX + reactionX, y: bobY + reactionY)
    }
}

extension View {
    func petMotion(
        state: AgentPetState,
        elapsed: TimeInterval,
        reaction: PetReaction = .none,
        reactionElapsed: TimeInterval? = nil,
        reactionScaleLimit: Double? = nil
    ) -> some View {
        modifier(
            PetMotionModifier(
                state: state,
                elapsed: elapsed,
                reaction: reaction,
                reactionElapsed: reactionElapsed,
                reactionScaleLimit: reactionScaleLimit
            )
        )
    }
}
