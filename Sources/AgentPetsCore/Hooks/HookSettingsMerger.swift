import Foundation

public enum HookSettingsMerger {
    public static let installedEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse",
        "PostToolUse", "Notification", "Stop", "SessionEnd"
    ]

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
            if !containsCommand(entries, command: command) {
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
                inner.removeAll { ($0["command"] as? String) == command }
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

    private static func containsCommand(_ entries: [[String: Any]], command: String) -> Bool {
        entries.contains { entry in
            (entry["hooks"] as? [[String: Any]])?.contains { ($0["command"] as? String) == command } ?? false
        }
    }
}
