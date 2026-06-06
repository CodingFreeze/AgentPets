import Foundation

public enum LongRunningEvaluator {
    public static let activeStates: Set<AgentPetState> = [.coding, .researching]

    public static func staleActiveIds(
        sessions: [PetSession],
        now: Date,
        thresholdSeconds: Double
    ) -> [String] {
        sessions
            .filter { activeStates.contains($0.state) }
            .filter { now.timeIntervalSince($0.updatedAt) >= thresholdSeconds }
            .map(\.id)
    }
}
