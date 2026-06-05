import SwiftUI
import AgentPetsCore

struct StatusBadgeView: View {
    let state: AgentPetState

    var body: some View {
        Text(symbol)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 22, height: 22)
            .background(color)
            .clipShape(Circle())
    }

    private var symbol: String {
        switch state {
        case .idle: return "-"
        case .coding: return "<"
        case .researching: return "?"
        case .waitingForUser: return "!"
        case .done: return "+"
        case .blocked: return "!"
        case .error: return "x"
        case .longRunning: return "~"
        }
    }

    private var color: Color {
        switch state {
        case .idle: return .secondary
        case .coding: return .blue
        case .researching: return .cyan
        case .waitingForUser: return .yellow
        case .done: return .green
        case .blocked: return .orange
        case .error: return .red
        case .longRunning: return .purple
        }
    }
}
