import Foundation

public enum HookSettingsMerger {
    public static let installedEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse",
        "PostToolUse", "Notification", "Stop", "SessionEnd"
    ]

    /// True for any command that is an `agent-pets hook` invocation, regardless of the
    /// absolute path it was installed from. Lets uninstall remove a hook installed by a
    /// differently-located binary (a stable marker, not an exact-string match).
    public static func isAgentPetsHookCommand(_ command: String) -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasSuffix(" hook") else { return false }
        let pathPart = String(trimmed.dropLast(" hook".count)).trimmingCharacters(in: .whitespaces)
        guard !pathPart.isEmpty else { return false }
        return (pathPart as NSString).lastPathComponent == "agent-pets"
    }

    public static func install(into settings: [String: Any], command: String) -> [String: Any] {
        var settings = settings
        var hooks = settings["hooks"] as? [String: Any] ?? [:]

        for event in installedEvents {
            // Preserve an existing value of an unrecognized shape rather than
            // overwriting a user's hand-edited config. Only nil or a proper
            // array-of-objects is safe to extend.
            if let existing = hooks[event], !(existing is [[String: Any]]) {
                continue
            }
            var entries = hooks[event] as? [[String: Any]] ?? []
            // Use marker-based detection so installing from a different path doesn't add
            // a second agent-pets hook. If an old-path agent-pets hook is already present
            // we leave it untouched (idempotent across path changes); the next uninstall
            // cycle will cleanly remove it by marker. This is the simplest safe choice —
            // we never mutate what the user may have edited.
            if !containsAgentPetsHook(entries) {
                entries.append(["hooks": [["type": "command", "command": command]]])
            }
            hooks[event] = entries
        }

        settings["hooks"] = hooks
        return settings
    }

    public static func uninstall(from settings: [String: Any], command: String) -> [String: Any] {
        var settings = settings
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }

        for event in installedEvents {
            guard var entries = hooks[event] as? [[String: Any]] else { continue }
            entries = entries.compactMap { entry -> [String: Any]? in
                guard var inner = entry["hooks"] as? [[String: Any]] else { return entry }
                // Remove by marker (not exact string) so a hook installed from a different
                // binary path is still cleaned up on uninstall.
                inner.removeAll { ($0["command"] as? String).map(isAgentPetsHookCommand) ?? false }
                if inner.isEmpty { return nil } // drop now-empty matcher entries
                var entry = entry
                entry["hooks"] = inner
                return entry
            }
            if entries.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = entries
            }
        }

        if hooks.isEmpty {
            settings.removeValue(forKey: "hooks")
        } else {
            settings["hooks"] = hooks
        }
        return settings
    }

    /// Returns true if any entry in the array already contains an agent-pets hook command
    /// (by marker, not exact path match).
    private static func containsAgentPetsHook(_ entries: [[String: Any]]) -> Bool {
        entries.contains { entry in
            (entry["hooks"] as? [[String: Any]])?.contains {
                ($0["command"] as? String).map(isAgentPetsHookCommand) ?? false
            } ?? false
        }
    }
}
