import XCTest
@testable import AgentPetsCore

final class RunCommandTests: XCTestCase {
    func testRunCommandParsesPetOptionsBeforeSeparator() throws {
        let command = try AgentPetsRunCommand.parse([
            "--id", "abc",
            "--name", "Frontend",
            "--project", "/tmp/repo",
            "--",
            "echo", "hello"
        ])

        XCTAssertEqual(command.id, "abc")
        XCTAssertEqual(command.name, "Frontend")
        XCTAssertEqual(command.projectPath, "/tmp/repo")
        XCTAssertEqual(command.executable, "echo")
        XCTAssertEqual(command.arguments, ["hello"])
    }

    func testRunCommandRequiresSeparatorAndChildCommand() {
        XCTAssertThrowsError(try AgentPetsRunCommand.parse(["--name", "Frontend"])) { error in
            XCTAssertEqual(String(describing: error), "usage: agent-pets run [--id id] [--name name] [--project path] [--appearance id] [--tool id] [--coarse] -- <command> [args...]")
        }
    }

    func testRunCommandLaunchesThroughEnvForPathLookup() throws {
        let command = try AgentPetsRunCommand.parse(["--", "echo", "hello"])

        XCTAssertEqual(command.launchExecutablePath, "/usr/bin/env")
        XCTAssertEqual(command.launchArguments, ["echo", "hello"])
    }

    func testExitCodeZeroMapsToDoneState() {
        let update = AgentPetsRunExitMapping.update(forExitCode: 0)

        XCTAssertEqual(update.state, .done)
        XCTAssertEqual(update.message, "Process completed successfully")
    }

    func testNonzeroExitCodeMapsToErrorStateWithUsefulMessage() {
        let update = AgentPetsRunExitMapping.update(forExitCode: 7)

        XCTAssertEqual(update.state, .error)
        XCTAssertEqual(update.message, "Process exited with status 7")
    }

    func testParsesAppearanceToolAndCoarseFlags() throws {
        let command = try AgentPetsRunCommand.parse(
            ["--name", "Run", "--appearance", "agent-dog", "--tool", "codex", "--coarse", "--", "echo", "hi"])
        XCTAssertEqual(command.appearanceId, "agent-dog")
        XCTAssertEqual(command.tool, "codex")
        XCTAssertTrue(command.coarse)
    }

    func testRunFlagsDefaultToNil() throws {
        let command = try AgentPetsRunCommand.parse(["--name", "Run", "--", "echo", "hi"])
        XCTAssertNil(command.appearanceId)
        XCTAssertNil(command.tool)
        XCTAssertFalse(command.coarse)
    }
}
