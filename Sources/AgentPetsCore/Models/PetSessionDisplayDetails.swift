import Foundation

public enum PetSessionDisplayDetails {
    public static func hoverText(for session: PetSession, now: Date = Date()) -> String {
        var lines = [session.name, displayState(session.state)]

        if let project = projectLabel(for: session.projectPath) {
            lines.append("Project: \(project)")
        }

        if let message = session.lastMessage, !message.isEmpty {
            lines.append("Last message: \(message)")
        }

        lines.append("Updated: \(relativeUpdated(at: session.updatedAt, now: now))")
        return lines.joined(separator: "\n")
    }

    private static func displayState(_ state: AgentPetState) -> String {
        state.rawValue
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }

    private static func projectLabel(for path: String?) -> String? {
        guard let path, !path.isEmpty else { return nil }
        let name = URL(fileURLWithPath: path).lastPathComponent
        return name.isEmpty ? path : name
    }

    private static func relativeUpdated(at date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case 0..<30:
            return "just now"
        case 30..<60:
            return "1 min ago"
        case 60..<3_600:
            let minutes = seconds / 60
            return "\(minutes) min ago"
        case 3_600..<86_400:
            let hours = seconds / 3_600
            return hours == 1 ? "1 hr ago" : "\(hours) hr ago"
        default:
            let days = seconds / 86_400
            return days == 1 ? "1 day ago" : "\(days) days ago"
        }
    }
}
