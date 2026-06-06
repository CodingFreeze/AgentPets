import Foundation

public struct PetDisplayTransition: Equatable, Sendable {
    public let petId: String
    public let state: AgentPetState
    public let initialReaction: PetReaction

    public init(petId: String, state: AgentPetState, initialReaction: PetReaction) {
        self.petId = petId
        self.state = state
        self.initialReaction = initialReaction
    }
}

/// Tracks the last observed state per pet so view rebuilds can still play transition reactions.
public struct PetStateTransitionTracker: Sendable {
    private var lastStateById: [String: AgentPetState] = [:]

    public init() {}

    public mutating func transitions(for sessions: [PetSession]) -> [PetDisplayTransition] {
        let activeIds = Set(sessions.map(\.id))
        lastStateById = lastStateById.filter { activeIds.contains($0.key) }

        return sessions.map { session in
            PetDisplayTransition(
                petId: session.id,
                state: session.state,
                initialReaction: reaction(for: session.id, state: session.state)
            )
        }
    }

    private mutating func reaction(for petId: String, state: AgentPetState) -> PetReaction {
        defer { lastStateById[petId] = state }

        guard let previous = lastStateById[petId] else {
            return .none
        }
        guard previous != state else {
            return .none
        }
        return PetReaction.forTransition(from: previous, to: state)
    }
}
