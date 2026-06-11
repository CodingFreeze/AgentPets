import SwiftUI
import AgentPetsCore

/// Live animated preview of a pet for the detail editor.
///
/// Reuses the production `AnimatedSpriteView` so the stage shows the real sprite for the
/// given `appearanceId` + `state`. That view already drives reaction-on-state-change
/// (via `PetReaction.forTransition`) and a continuous idle bob/drift through `petMotion`.
/// This wrapper layers on:
///   - `.scaleEffect(scale)` so the Size slider previews live.
///   - a gentle periodic "idle" reaction (~2.2s) when the pet is not busy/attention,
///     so a parked pet still feels alive.
///   - reduced-motion support: the idle loop is disabled and no extra reaction is injected.
struct PetStageView: View {
    let appearanceId: String
    let state: AgentPetState
    let scale: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Driven by the idle timer; alternates so `AnimatedSpriteView.onChange(of:)` retriggers.
    @State private var idleReaction: PetReaction = .none
    @State private var idleToggle = false

    private let idleInterval: TimeInterval = 2.2

    var body: some View {
        AnimatedSpriteView(
            state: state,
            appearanceId: appearanceId,
            initialReaction: reduceMotion ? .none : idleReaction
        )
        .scaleEffect(reduceMotion ? min(scale, 1.0) : scale)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.7), value: scale)
        .task(id: timerKey) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(idleInterval * 1_000_000_000))
                if Task.isCancelled { return }
                guard !state.isBusy else { continue }
                idleToggle.toggle()
                idleReaction = reaction(for: state, toggle: idleToggle)
            }
        }
    }

    /// Re-key the idle loop whenever inputs that should restart it change.
    private var timerKey: String { "\(appearanceId)-\(state.rawValue)-\(reduceMotion)" }

    /// Idle reaction for non-busy states only.
    ///
    /// The caller's `isBusy` guard (`continue`s on `.coding/.researching/.longRunning`)
    /// ensures this is never reached for busy states, so those cases are unreachable.
    /// done -> celebrate, error/blocked -> shake (nudge), waitingForUser -> look (nudge),
    /// idle -> gentle pulse.
    private func reaction(for state: AgentPetState, toggle: Bool) -> PetReaction {
        switch state {
        case .done:
            return .celebrate
        case .error, .blocked:
            return .nudge(x: toggle ? 5 : -5, y: 0)
        case .waitingForUser:
            return .nudge(x: toggle ? 6 : -6, y: 0)
        case .idle:
            return .pulse(peakScale: 1.05)
        case .coding, .researching, .longRunning:
            // Unreachable: the isBusy guard filters these out before this function is called.
            preconditionFailure("reaction(for:) called with busy state \(state)")
        }
    }
}

private extension AgentPetState {
    /// "Busy" = actively working; we leave the sprite's own motion alone and skip idle injection.
    var isBusy: Bool {
        switch self {
        case .coding, .researching, .longRunning:
            return true
        case .idle, .waitingForUser, .blocked, .error, .done:
            return false
        }
    }
}
