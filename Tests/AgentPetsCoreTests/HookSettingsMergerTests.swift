import XCTest
@testable import AgentPetsCore

final class HookSettingsMergerTests: XCTestCase {
    let command = "agent-pets hook"

    private func commands(_ settings: [String: Any], event: String) -> [String] {
        guard let hooks = settings["hooks"] as? [String: Any],
              let entries = hooks[event] as? [[String: Any]] else { return [] }
        return entries.flatMap { entry -> [String] in
            (entry["hooks"] as? [[String: Any]])?.compactMap { $0["command"] as? String } ?? []
        }
    }

    func testInstallAddsAllEvents() {
        let result = HookSettingsMerger.install(into: [:], command: command)
        for event in HookSettingsMerger.installedEvents {
            XCTAssertTrue(commands(result, event: event).contains(command), event)
        }
    }

    func testInstallPreservesExistingHooks() {
        let existing: [String: Any] = [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "echo user-hook"]]]]]
        ]
        let result = HookSettingsMerger.install(into: existing, command: command)
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains("echo user-hook"))
        XCTAssertTrue(stop.contains(command))
    }

    func testInstallIsIdempotent() {
        let once = HookSettingsMerger.install(into: [:], command: command)
        let twice = HookSettingsMerger.install(into: once, command: command)
        for event in HookSettingsMerger.installedEvents {
            XCTAssertEqual(commands(twice, event: event).filter { $0 == command }.count, 1, event)
        }
    }

    func testUninstallRemovesOnlyOurCommand() {
        let installed = HookSettingsMerger.install(into: [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "echo user-hook"]]]]]
        ], command: command)
        let result = HookSettingsMerger.uninstall(from: installed, command: command)
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains("echo user-hook"))
        XCTAssertFalse(stop.contains(command))
        // Events that only had our hook should be gone entirely.
        XCTAssertTrue(commands(result, event: "Notification").isEmpty)
    }

    func testUninstallPreservesUnrelatedTopLevelKeys() {
        var settings = HookSettingsMerger.install(into: ["model": "opus"], command: command)
        settings = HookSettingsMerger.uninstall(from: settings, command: command)
        XCTAssertEqual(settings["model"] as? String, "opus")
    }

    func testInstallDoesNotOverwriteMalformedEventValue() {
        // A user who hand-edited their settings with a non-array value at an event key.
        let settings: [String: Any] = ["hooks": ["PreToolUse": "some-string-value"]]
        let result = HookSettingsMerger.install(into: settings, command: command)
        let hooks = result["hooks"] as? [String: Any]
        XCTAssertEqual(hooks?["PreToolUse"] as? String, "some-string-value",
                       "install must not overwrite an unrecognized event value shape")
        // Other events are still installed normally.
        XCTAssertTrue(commands(result, event: "Stop").contains(command))
    }

    // MARK: - Marker-based matching (M2 review item #2)

    func testIsAgentPetsHookCommand_matchingCases() {
        XCTAssertTrue(HookSettingsMerger.isAgentPetsHookCommand("/usr/local/bin/agent-pets hook"))
        XCTAssertTrue(HookSettingsMerger.isAgentPetsHookCommand("/Users/x/.build/debug/agent-pets hook"))
        XCTAssertTrue(HookSettingsMerger.isAgentPetsHookCommand("  /some/path/agent-pets hook  "))
        // Quoted path containing a space (the real install case under "Application Support").
        XCTAssertTrue(HookSettingsMerger.isAgentPetsHookCommand(
            "'/Users/x/Library/Application Support/AgentPets/bin/agent-pets' hook"))
        XCTAssertTrue(HookSettingsMerger.isAgentPetsHookCommand(
            "\"/Users/x/Library/Application Support/AgentPets/bin/agent-pets\" hook"))
    }

    func testIsAgentPetsHookCommand_nonMatchingCases() {
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand("/usr/bin/other-tool hook"))
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand("agent-pets-helper hook"))
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand("/x/agent-pets serve"))
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand("mytool hook"))
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand("hook"))
        XCTAssertFalse(HookSettingsMerger.isAgentPetsHookCommand(""))
    }

    func testUninstallRemovesHookInstalledFromDifferentPath() {
        // Core regression: hook installed at /old/agent-pets hook; uninstall called with /new/agent-pets hook
        let oldCommand = "/old/path/agent-pets hook"
        let newCommand = "/new/path/agent-pets hook"
        let settings = HookSettingsMerger.install(into: [:], command: oldCommand)
        // Verify it was installed under the old path
        XCTAssertTrue(commands(settings, event: "Stop").contains(oldCommand))
        // Uninstall using the new path
        let result = HookSettingsMerger.uninstall(from: settings, command: newCommand)
        // The agent-pets hook should be gone entirely, regardless of which path it was installed from
        for event in HookSettingsMerger.installedEvents {
            XCTAssertTrue(commands(result, event: event).isEmpty,
                          "Expected no agent-pets hook left for event \(event)")
        }
    }

    func testUninstallDoesNotRemoveUnrelatedUserHooks() {
        // User's own unrelated hooks must survive uninstall
        let userHook1 = "/usr/bin/other hook"
        let userHook2 = "mytool hook"
        let base: [String: Any] = [
            "hooks": [
                "Stop": [
                    ["hooks": [["type": "command", "command": userHook1]]],
                    ["hooks": [["type": "command", "command": userHook2]]]
                ]
            ]
        ]
        let installed = HookSettingsMerger.install(into: base, command: "/old/agent-pets hook")
        let result = HookSettingsMerger.uninstall(from: installed, command: "/new/agent-pets hook")
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains(userHook1), "User hook \(userHook1) should be preserved")
        XCTAssertTrue(stop.contains(userHook2), "User hook \(userHook2) should be preserved")
        XCTAssertFalse(stop.contains("/old/agent-pets hook"), "Old agent-pets hook should be removed")
    }

    func testInstallFromTwoDifferentPathsProducesOnlyOneAgentPetsHookPerEvent() {
        // Installing twice from different paths must not produce duplicate agent-pets hooks
        let path1 = "/first/path/agent-pets hook"
        let path2 = "/second/path/agent-pets hook"
        let once = HookSettingsMerger.install(into: [:], command: path1)
        let twice = HookSettingsMerger.install(into: once, command: path2)
        for event in HookSettingsMerger.installedEvents {
            let cmds = commands(twice, event: event)
            let agentPetsCount = cmds.filter { HookSettingsMerger.isAgentPetsHookCommand($0) }.count
            XCTAssertEqual(agentPetsCount, 1,
                           "Expected exactly 1 agent-pets hook for event \(event), got \(agentPetsCount): \(cmds)")
        }
    }

    func testInstallFromDifferentPathPreservesUserHooks() {
        // User's pre-existing hooks must survive even when install is a no-op due to marker match
        let userHook = "echo user-hook"
        let base: [String: Any] = [
            "hooks": [
                "Stop": [["hooks": [["type": "command", "command": userHook]]]]
            ]
        ]
        let once = HookSettingsMerger.install(into: base, command: "/first/agent-pets hook")
        let twice = HookSettingsMerger.install(into: once, command: "/second/agent-pets hook")
        let stop = commands(twice, event: "Stop")
        XCTAssertTrue(stop.contains(userHook), "User hook must be preserved across install calls")
        let agentPetsCount = stop.filter { HookSettingsMerger.isAgentPetsHookCommand($0) }.count
        XCTAssertEqual(agentPetsCount, 1, "Still exactly one agent-pets hook")
    }

    // MARK: - Corrective install: path-change update (M2 review #2 fix)

    /// After installing from /old/agent-pets hook then /new/agent-pets hook, the stored
    /// command must be the NEW path (not the old one). Strengthens the existing count-only check.
    func testInstallFromTwoDifferentPathsStoresNewPath() {
        let oldPath = "/old/agent-pets hook"
        let newPath = "/new/agent-pets hook"
        let once = HookSettingsMerger.install(into: [:], command: oldPath)
        let twice = HookSettingsMerger.install(into: once, command: newPath)
        for event in HookSettingsMerger.installedEvents {
            let cmds = commands(twice, event: event)
            XCTAssertTrue(cmds.contains(newPath),
                          "Expected new path \(newPath) stored for event \(event), got \(cmds)")
            XCTAssertFalse(cmds.contains(oldPath),
                           "Old path \(oldPath) must be removed for event \(event), got \(cmds)")
        }
    }

    /// An event whose array contains BOTH a user hook and an old-path agent-pets hook:
    /// after install from a new path, user hook must be untouched AND agent-pets command updated.
    func testInstallUpdatesPathButPreservesUserHookInSameEvent() {
        let userHook = "/usr/bin/other hook"
        let oldAgentPets = "/old/path/agent-pets hook"
        let newAgentPets = "/new/path/agent-pets hook"
        let base: [String: Any] = [
            "hooks": [
                "Stop": [
                    ["hooks": [["type": "command", "command": userHook]]],
                    ["hooks": [["type": "command", "command": oldAgentPets]]]
                ]
            ]
        ]
        let result = HookSettingsMerger.install(into: base, command: newAgentPets)
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains(userHook),
                      "User hook must be untouched; got \(stop)")
        XCTAssertFalse(stop.contains(oldAgentPets),
                       "Old agent-pets path must be replaced; got \(stop)")
        XCTAssertTrue(stop.contains(newAgentPets),
                      "New agent-pets path must be stored; got \(stop)")
        let agentPetsCount = stop.filter { HookSettingsMerger.isAgentPetsHookCommand($0) }.count
        XCTAssertEqual(agentPetsCount, 1,
                       "Exactly one agent-pets command must remain; got \(agentPetsCount) in \(stop)")
    }

    /// Legacy pre-M3 bare command "agent-pets hook" (no absolute path) must be removed
    /// by uninstall even when called with a fully-qualified absolute path.
    func testUninstallRemovesBareLegacyCommand() {
        let bareCommand = "agent-pets hook"
        let absCommand = "/abs/path/agent-pets hook"
        // Seed settings with the pre-M3 bare command
        let base: [String: Any] = [
            "hooks": [
                "Stop": [["hooks": [["type": "command", "command": bareCommand]]]]
            ]
        ]
        let result = HookSettingsMerger.uninstall(from: base, command: absCommand)
        // The bare legacy command is an agent-pets hook by marker; it must be gone
        let stop = commands(result, event: "Stop")
        XCTAssertFalse(stop.contains(bareCommand),
                       "Bare legacy command must be removed by uninstall; got \(stop)")
    }
}
