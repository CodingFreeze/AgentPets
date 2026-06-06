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
}
