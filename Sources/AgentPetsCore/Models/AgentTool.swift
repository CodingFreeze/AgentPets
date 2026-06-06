import Foundation

public enum AgentTool: String, Codable, CaseIterable, Sendable {
    case claudeCode = "claude-code"
    case codex

    public var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        }
    }

    public var defaultAppearanceId: String {
        switch self {
        case .claudeCode: return "agent-cat"
        case .codex: return "agent-dog"
        }
    }

    public var defaultStateDepth: StateDepth {
        .rich
    }

    /// Tolerant lookup: unknown or nil identifiers fall back to Claude Code.
    public static func resolved(from rawValue: String?) -> AgentTool {
        guard let rawValue, let tool = AgentTool(rawValue: rawValue) else {
            return .claudeCode
        }
        return tool
    }
}
