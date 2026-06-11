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
        var pathPart = String(trimmed.dropLast(" hook".count)).trimmingCharacters(in: .whitespaces)
        // The emitted command shell-quotes the path (it may contain spaces, e.g.
        // "Application Support"). Strip a matching pair of surrounding quotes before
        // taking the last path component so quoted and unquoted forms both match.
        if pathPart.count >= 2,
           let first = pathPart.first, let last = pathPart.last,
           first == last, first == "'" || first == "\"" {
            pathPart = String(pathPart.dropFirst().dropLast())
        }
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
            // Corrective install: use marker-based detection to find any existing
            // agent-pets hook entry regardless of its stored path.
            //   - No agent-pets hook present → append a new entry (first install).
            //   - Agent-pets hook present with a DIFFERENT command → update its command
            //     in-place (binary moved, e.g. after `brew upgrade`). NEVER touch any
            //     user-owned hook command that does not pass isAgentPetsHookCommand.
            //   - Agent-pets hook present with the SAME command → leave as-is (idempotent).
            if let idx = entries.firstIndex(where: { entry in
                (entry["hooks"] as? [[String: Any]])?.contains {
                    ($0["command"] as? String).map(isAgentPetsHookCommand) ?? false
                } ?? false
            }) {
                // Entry exists — check whether the stored command already matches.
                let storedCmds = (entries[idx]["hooks"] as? [[String: Any]])?
                    .compactMap { $0["command"] as? String } ?? []
                if !storedCmds.contains(command) {
                    // Path changed: rewrite only the agent-pets inner command, preserving
                    // all other fields (e.g. "type", future keys) and the entry structure.
                    var inner = entries[idx]["hooks"] as? [[String: Any]] ?? []
                    inner = inner.map { cmd -> [String: Any] in
                        guard let storedCmd = cmd["command"] as? String,
                              isAgentPetsHookCommand(storedCmd) else {
                            return cmd // never touch non-agent-pets commands
                        }
                        var updated = cmd
                        updated["command"] = command
                        return updated
                    }
                    var entry = entries[idx]
                    entry["hooks"] = inner
                    entries[idx] = entry
                }
                // else: command already matches, nothing to do.
            } else {
                // No agent-pets hook found for this event yet — append.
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
}
