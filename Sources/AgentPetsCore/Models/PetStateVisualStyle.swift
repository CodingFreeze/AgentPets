import Foundation

public enum PetGlowRole: String, CaseIterable, Sendable {
    case neutral
    case active
    case research
    case attention
    case success
    case warning
    case danger
    case sustained
}

public struct PetStateVisualStyle: Equatable, Sendable {
    public let shortLabel: String
    public let badgeSymbol: String
    public let glowRole: PetGlowRole
    public let emphasizesAttention: Bool

    public static func style(for state: AgentPetState) -> PetStateVisualStyle {
        switch state {
        case .idle:
            return PetStateVisualStyle(
                shortLabel: "ID",
                badgeSymbol: "-",
                glowRole: .neutral,
                emphasizesAttention: false
            )
        case .coding:
            return PetStateVisualStyle(
                shortLabel: "CD",
                badgeSymbol: "<>",
                glowRole: .active,
                emphasizesAttention: false
            )
        case .researching:
            return PetStateVisualStyle(
                shortLabel: "RS",
                badgeSymbol: "?",
                glowRole: .research,
                emphasizesAttention: false
            )
        case .waitingForUser:
            return PetStateVisualStyle(
                shortLabel: "!!",
                badgeSymbol: "!!",
                glowRole: .attention,
                emphasizesAttention: true
            )
        case .done:
            return PetStateVisualStyle(
                shortLabel: "OK",
                badgeSymbol: "+",
                glowRole: .success,
                emphasizesAttention: false
            )
        case .blocked:
            return PetStateVisualStyle(
                shortLabel: "BL",
                badgeSymbol: "||",
                glowRole: .warning,
                emphasizesAttention: true
            )
        case .error:
            return PetStateVisualStyle(
                shortLabel: "ER",
                badgeSymbol: "x",
                glowRole: .danger,
                emphasizesAttention: true
            )
        case .longRunning:
            return PetStateVisualStyle(
                shortLabel: "LR",
                badgeSymbol: "~",
                glowRole: .sustained,
                emphasizesAttention: false
            )
        }
    }
}

public extension AgentPetState {
    var visualStyle: PetStateVisualStyle {
        PetStateVisualStyle.style(for: self)
    }
}
