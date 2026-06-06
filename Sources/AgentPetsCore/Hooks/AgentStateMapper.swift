import Foundation

public enum AgentStateMapper {
    private static let editingTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit", "Bash"]
    private static let researchTools: Set<String> = ["Read", "Grep", "Glob", "WebSearch", "WebFetch", "Task"]

    public static func outcome(for event: HookEvent, depth: StateDepth) -> HookOutcome {
        let rich = richOutcome(for: event)
        guard depth == .coarse else { return rich }
        return collapse(rich)
    }

    private static func richOutcome(for event: HookEvent) -> HookOutcome {
        switch event.eventName {
        case "SessionStart":
            return .spawn(.coding)
        case "UserPromptSubmit":
            return .setState(.coding)
        case "PreToolUse":
            if let tool = event.toolName, researchTools.contains(tool) {
                return .setState(.researching)
            }
            return .setState(.coding) // editing tools + unknown tools
        case "PostToolUse":
            return event.success == false ? .setState(.blocked) : .ignore
        case "Notification", "PermissionRequest":
            // "Notification" = Claude Code; "PermissionRequest" = Codex. Both signal the
            // agent is paused awaiting the user. Codex hooks reuse Claude's payload schema.
            return .setState(.waitingForUser)
        case "Stop":
            return .setState(.done)
        case "SessionEnd":
            return .remove
        default:
            return .ignore
        }
    }

    /// Coarse mode drops only the coding/researching distinction.
    private static func collapse(_ outcome: HookOutcome) -> HookOutcome {
        switch outcome {
        case .spawn(.researching): return .spawn(.coding)
        case .setState(.researching): return .setState(.coding)
        default: return outcome
        }
    }
}
