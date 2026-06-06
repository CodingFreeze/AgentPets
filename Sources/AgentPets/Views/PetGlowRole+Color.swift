import SwiftUI
import AgentPetsCore

extension PetGlowRole {
    var color: Color {
        switch self {
        case .neutral: return .gray
        case .active: return .blue
        case .research: return .cyan
        case .attention: return .yellow
        case .success: return .green
        case .warning: return .orange
        case .danger: return .red
        case .sustained: return .purple
        }
    }

    var badgeColor: Color {
        self == .neutral ? .secondary : color
    }
}
