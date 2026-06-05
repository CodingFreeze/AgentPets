import SwiftUI
import AgentPetsCore

struct PetView: View {
    let session: PetSession

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(glowColor.opacity(0.18))
                    .frame(width: 88, height: 88)
                    .overlay(
                        Text(face)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .frame(width: 74, height: 46)
                    )
                    .shadow(
                        color: glowColor.opacity(0.5),
                        radius: session.state.isAttentionState ? 12 : 4
                    )

                StatusBadgeView(state: session.state)
                    .offset(x: 6, y: -6)
            }

            Text(session.name)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 96)
        }
        .padding(8)
        .background(.clear)
        .help(helpText)
    }

    private var face: String {
        switch session.state {
        case .idle: return "zZ"
        case .coding: return "</>"
        case .researching: return "??"
        case .waitingForUser: return "!"
        case .done: return "OK"
        case .blocked: return "!!"
        case .error: return "X"
        case .longRunning: return ".."
        }
    }

    private var glowColor: Color {
        switch session.state {
        case .idle: return .gray
        case .coding: return .blue
        case .researching: return .cyan
        case .waitingForUser: return .yellow
        case .done: return .green
        case .blocked: return .orange
        case .error: return .red
        case .longRunning: return .purple
        }
    }

    private var helpText: String {
        [session.name, session.state.rawValue, session.lastMessage]
            .compactMap { $0 }
            .joined(separator: " - ")
    }
}
