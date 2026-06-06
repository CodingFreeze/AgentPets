import Foundation

public enum AgentPetsRunCommandError: Error, CustomStringConvertible, Equatable {
    case usage

    public var description: String {
        switch self {
        case .usage:
            return AgentPetsRunCommand.usage
        }
    }
}

public struct AgentPetsRunCommand: Equatable, Sendable {
    public var id: String?
    public var name: String
    public var projectPath: String?
    public var appearanceId: String?
    public var tool: String?
    public var coarse: Bool
    public var executable: String
    public var arguments: [String]

    public init(
        id: String? = nil,
        name: String = "Agent",
        projectPath: String? = nil,
        appearanceId: String? = nil,
        tool: String? = nil,
        coarse: Bool = false,
        executable: String,
        arguments: [String] = []
    ) {
        self.id = id
        self.name = name
        self.projectPath = projectPath
        self.appearanceId = appearanceId
        self.tool = tool
        self.coarse = coarse
        self.executable = executable
        self.arguments = arguments
    }

    public static func parse(_ arguments: [String]) throws -> AgentPetsRunCommand {
        guard let separatorIndex = arguments.firstIndex(of: "--") else {
            throw AgentPetsRunCommandError.usage
        }

        let optionArguments = Array(arguments[..<separatorIndex])
        let childArguments = Array(arguments[(separatorIndex + 1)...])
        guard let executable = childArguments.first else {
            throw AgentPetsRunCommandError.usage
        }

        return AgentPetsRunCommand(
            id: value(after: "--id", in: optionArguments),
            name: value(after: "--name", in: optionArguments) ?? "Agent",
            projectPath: value(after: "--project", in: optionArguments),
            appearanceId: value(after: "--appearance", in: optionArguments),
            tool: value(after: "--tool", in: optionArguments),
            coarse: optionArguments.contains("--coarse"),
            executable: executable,
            arguments: Array(childArguments.dropFirst())
        )
    }

    public static let usage = "usage: agent-pets run [--id id] [--name name] [--project path] [--appearance id] [--tool id] [--coarse] -- <command> [args...]"

    public var launchExecutablePath: String {
        "/usr/bin/env"
    }

    public var launchArguments: [String] {
        [executable] + arguments
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
}

public enum AgentPetsRunExitMapping {
    public static func update(forExitCode exitCode: Int32) -> UpdatePetStateRequest {
        if exitCode == 0 {
            return UpdatePetStateRequest(state: .done, message: "Process completed successfully")
        }

        return UpdatePetStateRequest(
            state: .error,
            message: "Process exited with status \(exitCode)"
        )
    }
}
