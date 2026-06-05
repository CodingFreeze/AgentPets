import Foundation

public enum AgentPetState: String, Codable, CaseIterable, Sendable {
    case idle
    case coding
    case researching
    case waitingForUser = "waiting_for_user"
    case done
    case blocked
    case error
    case longRunning = "long_running"

    public var isAttentionState: Bool {
        switch self {
        case .waitingForUser, .blocked, .error:
            return true
        case .idle, .coding, .researching, .done, .longRunning:
            return false
        }
    }

    public var soundEvent: PetSoundEvent? {
        switch self {
        case .waitingForUser:
            return .attention
        case .done:
            return .done
        case .blocked:
            return .blocked
        case .error:
            return .error
        case .idle, .coding, .researching, .longRunning:
            return nil
        }
    }
}

public enum PetSoundEvent: String, Codable, Sendable {
    case spawned
    case attention
    case done
    case blocked
    case error
}
