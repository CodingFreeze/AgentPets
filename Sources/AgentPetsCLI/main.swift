import Foundation
import AgentPetsCore

enum CLIError: Error, CustomStringConvertible {
    case usage(String)
    case invalidState(String)
    case server(String)

    var description: String {
        switch self {
        case .usage(let message), .invalidState(let message), .server(let message):
            return message
        }
    }
}

struct AgentPetsCLI {
    let baseURL = URL(string: "http://127.0.0.1:47771")!

    func run(arguments: [String]) async throws -> Int32 {
        guard let command = arguments.first else {
            throw CLIError.usage(Self.usage)
        }

        switch command {
        case "spawn":
            try await spawn(Array(arguments.dropFirst()))
        case "set":
            try await set(Array(arguments.dropFirst()))
        case "remove":
            try await remove(Array(arguments.dropFirst()))
        case "scale":
            try await scale(Array(arguments.dropFirst()))
        case "run":
            return try await runCommand(Array(arguments.dropFirst()))
        case "lineup":
            try await lineup(Array(arguments.dropFirst()))
        case "demo":
            try await postEmpty(path: "/v1/demo")
            print("started demo")
        case "list":
            let response: PetsListResponse = try await get(path: "/v1/pets")
            for pet in response.pets {
                print("\(pet.id)\t\(pet.state.rawValue)\t\(pet.name)")
            }
        case "hook":
            await runHook(Array(arguments.dropFirst()))
            return 0
        case "install-hooks":
            try installHooks(Array(arguments.dropFirst()), install: true)
        case "uninstall-hooks":
            try installHooks(Array(arguments.dropFirst()), install: false)
        default:
            throw CLIError.usage(Self.usage)
        }
        return 0
    }

    private func spawn(_ args: [String]) async throws {
        let name = value(after: "--name", in: args) ?? "Agent"
        let id = value(after: "--id", in: args)
        let projectPath = value(after: "--project", in: args)
        let stateValue = value(after: "--state", in: args)
        let appearanceId = value(after: "--appearance", in: args)
        let tool = value(after: "--tool", in: args)
        let state = try stateValue.map(parseState)
        let request = SpawnPetRequest(
            id: id,
            name: name,
            projectPath: projectPath,
            state: state,
            appearanceId: appearanceId,
            tool: tool
        )
        let pet: PetSession = try await post(path: "/v1/pets", body: request)
        print("\(pet.id)\t\(pet.state.rawValue)\t\(pet.name)")
    }

    private func set(_ args: [String]) async throws {
        guard args.count >= 2 else {
            throw CLIError.usage("usage: agent-pets set <id> <state> [--message text]")
        }
        let id = try escapedPathComponent(args[0])
        let state = try parseState(args[1])
        let message = value(after: "--message", in: args)
        let request = UpdatePetStateRequest(state: state, message: message)
        let pet: PetSession = try await post(path: "/v1/pets/\(id)/state", body: request)
        print("\(pet.id)\t\(pet.state.rawValue)\t\(pet.name)")
    }

    private func remove(_ args: [String]) async throws {
        guard let rawId = args.first else {
            throw CLIError.usage("usage: agent-pets remove <id>")
        }
        let id = try escapedPathComponent(rawId)
        try await delete(path: "/v1/pets/\(id)")
        print("removed \(rawId)")
    }

    private func scale(_ args: [String]) async throws {
        guard args.count == 2, let scale = Double(args[1]) else {
            throw CLIError.usage("usage: agent-pets scale <id> <value>")
        }
        let id = try escapedPathComponent(args[0])
        let pet: PetSession = try await post(path: "/v1/pets/\(id)/scale", body: UpdatePetScaleRequest(scale: scale))
        print("\(pet.id)\t\(pet.scale)\t\(pet.name)")
    }

    private func lineup(_ args: [String]) async throws {
        var edge = LineupEdge.right
        var spacing = 12.0
        var index = 0

        while index < args.count {
            switch args[index] {
            case "--edge":
                guard args.indices.contains(index + 1),
                      let parsedEdge = LineupEdge(rawValue: args[index + 1]) else {
                    throw CLIError.usage("usage: agent-pets lineup [--edge right|left|top|bottom] [--spacing points]")
                }
                edge = parsedEdge
                index += 2
            case "--spacing":
                guard args.indices.contains(index + 1),
                      let parsedSpacing = Double(args[index + 1]) else {
                    throw CLIError.usage("usage: agent-pets lineup [--edge right|left|top|bottom] [--spacing points]")
                }
                spacing = parsedSpacing
                index += 2
            default:
                throw CLIError.usage("usage: agent-pets lineup [--edge right|left|top|bottom] [--spacing points]")
            }
        }

        try await post(path: "/v1/layout/lineup", body: LineupRequest(edge: edge, spacing: spacing))
        print("lined up pets")
    }

    private func runCommand(_ args: [String]) async throws -> Int32 {
        let command: AgentPetsRunCommand
        do {
            command = try AgentPetsRunCommand.parse(args)
        } catch let error as AgentPetsRunCommandError {
            throw CLIError.usage(error.description)
        }

        let spawnRequest = SpawnPetRequest(
            id: command.id,
            name: command.name,
            projectPath: command.projectPath,
            state: .coding,
            appearanceId: command.appearanceId,
            tool: command.tool
        )
        let pet: PetSession = try await post(path: "/v1/pets", body: spawnRequest)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.launchExecutablePath)
        process.arguments = command.launchArguments
        process.standardOutput = FileHandle.standardOutput
        process.standardError = FileHandle.standardError
        // Export the wrapper's choices so any hooks the child fires (e.g. wrapping
        // `claude`) inherit the same tool/appearance/state-depth. The wrapper's own
        // lifecycle stays the fixed coding→done/error mapping; `--coarse` only takes
        // effect through the child's hook driver via AGENTPETS_STATE_DEPTH.
        process.environment = childEnvironment(for: command)
        do {
            try process.run()
        } catch {
            let petID = try escapedPathComponent(pet.id)
            let update = UpdatePetStateRequest(
                state: .error,
                message: "Failed to launch process: \(error.localizedDescription)"
            )
            _ = try? await post(path: "/v1/pets/\(petID)/state", body: update) as PetSession
            throw error
        }
        process.waitUntilExit()

        let exitCode = process.terminationStatus
        let update = AgentPetsRunExitMapping.update(forExitCode: exitCode)
        let petID = try escapedPathComponent(pet.id)
        do {
            _ = try await post(path: "/v1/pets/\(petID)/state", body: update) as PetSession
        } catch {
            writeStandardError("warning: failed to update pet state after command exit: \(error)")
        }
        return exitCode
    }

    /// The child process environment, extended with the wrapper's pet choices so any
    /// hooks the child fires inherit them. Existing env values are preserved.
    private func childEnvironment(for command: AgentPetsRunCommand) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        if let tool = command.tool {
            environment["AGENTPETS_TOOL"] = tool
        }
        if let appearance = command.appearanceId {
            environment["AGENTPETS_APPEARANCE"] = appearance
        }
        if command.coarse {
            environment["AGENTPETS_STATE_DEPTH"] = "coarse"
        }
        return environment
    }

    /// Drives a pet from a Claude Code hook event on stdin. Never throws or exits non-zero:
    /// a pet failure must never break the host session.
    private func runHook(_ args: [String]) async {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        guard let event = HookEvent(json: data), let sessionId = event.sessionId else {
            return
        }

        let loader = PetConfigLoader.applicationSupportLoader()
        let global = loader.loadGlobal()
        let project = event.cwd.flatMap { loader.loadProject(startingAt: $0) }
        let tool = AgentTool.resolved(from: ProcessInfo.processInfo.environment["AGENTPETS_TOOL"])
        let overrides = environmentOverrides()
        let config = PetConfigResolver.resolve(tool: tool, overrides: overrides, project: project, global: global)

        let registry = SessionRegistry.applicationSupportRegistry()

        switch AgentStateMapper.outcome(for: event, depth: config.stateDepth) {
        case .spawn(let state):
            let name = event.cwd.map { ($0 as NSString).lastPathComponent } ?? "Agent"
            let request = SpawnPetRequest(
                id: sessionId, name: name, projectPath: event.cwd,
                state: state, appearanceId: config.appearanceId, tool: config.tool.rawValue,
                soundEnabled: config.soundEnabled
            )
            await postQuietly(path: "/v1/pets", body: request)
            if let cwd = event.cwd { registry.register(petId: sessionId, cwd: cwd) }
        case .setState(let state):
            guard let id = try? escapedPathComponent(sessionId) else { return }
            await postQuietly(path: "/v1/pets/\(id)/state", body: UpdatePetStateRequest(state: state, message: event.toolName))
        case .end:
            // SessionEnd: mark the pet `done` + ended; the app auto-removes it after the
            // configured linger window. We unregister from the cache immediately — a stale
            // entry is a harmless lookup miss, so this is fine even if the POST didn't land.
            guard let id = try? escapedPathComponent(sessionId) else { return }
            await postEmptyQuietly(path: "/v1/pets/\(id)/end")
            if let cwd = event.cwd { registry.unregister(cwd: cwd, petId: sessionId) }
        case .remove:
            // Defensive: no current hook event maps to .remove (SessionEnd → .end), but if a
            // future event does, delete the pet and clear its registry entry so a stale cwd
            // lookup can't leak into the next session in the same directory.
            guard let id = try? escapedPathComponent(sessionId) else { return }
            await deleteQuietly(path: "/v1/pets/\(id)")
            if let cwd = event.cwd { registry.unregister(cwd: cwd, petId: sessionId) }
        case .ignore:
            break
        }
    }

    private func environmentOverrides() -> PetConfigOverrides? {
        let env = ProcessInfo.processInfo.environment
        let appearance = env["AGENTPETS_APPEARANCE"]
        let depth = env["AGENTPETS_STATE_DEPTH"].flatMap(StateDepth.init(rawValue:))
        let sound = env["AGENTPETS_SOUND"].map { $0 == "1" || $0.lowercased() == "true" }
        if appearance == nil && depth == nil && sound == nil { return nil }
        return PetConfigOverrides(appearance: appearance, stateDepth: depth, sound: sound)
    }

    /// POST with a short timeout that swallows connection failures (app not running).
    private func postQuietly<T: Encodable>(path: String, body: T) async {
        var request = URLRequest(url: url(path: path), timeoutInterval: 1.5)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let httpBody = try? JSONCoding.encoder.encode(body) else { return }
        request.httpBody = httpBody
        _ = try? await URLSession.shared.data(for: request)
    }

    private func deleteQuietly(path: String) async {
        var request = URLRequest(url: url(path: path), timeoutInterval: 1.5)
        request.httpMethod = "DELETE"
        _ = try? await URLSession.shared.data(for: request)
    }

    /// POST with no body and a short timeout that swallows connection failures.
    private func postEmptyQuietly(path: String) async {
        var request = URLRequest(url: url(path: path), timeoutInterval: 1.5)
        request.httpMethod = "POST"
        _ = try? await URLSession.shared.data(for: request)
    }

    private func installHooks(_ args: [String], install: Bool) throws {
        let subcommand = install ? "install-hooks" : "uninstall-hooks"
        var useProject = false
        var dryRun = false
        for arg in args {
            switch arg {
            case "--project": useProject = true
            case "--dry-run": dryRun = true
            default:
                throw CLIError.usage("usage: agent-pets \(subcommand) [--project] [--dry-run]")
            }
        }

        let homeDir = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        let settingsURL = useProject
            ? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".claude/settings.json")
            : URL(fileURLWithPath: homeDir).appendingPathComponent(".claude/settings.json")

        let command = hookInstallCommand()
        let fileExists = FileManager.default.fileExists(atPath: settingsURL.path)

        // If the file exists but is not valid JSON, refuse rather than silently
        // discarding the user's settings.
        var settings: [String: Any] = [:]
        if let data = try? Data(contentsOf: settingsURL) {
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw CLIError.server("\(settingsURL.path) is not valid JSON — refusing to modify it. Fix or remove it, then retry.")
            }
            settings = object
        }

        let updated = install
            ? HookSettingsMerger.install(into: settings, command: command)
            : HookSettingsMerger.uninstall(from: settings, command: command)

        let output = try JSONSerialization.data(withJSONObject: updated, options: [.prettyPrinted, .sortedKeys])

        if dryRun {
            FileHandle.standardOutput.write(output)
            print("\n(dry run — \(settingsURL.path) not modified)")
            return
        }

        // Don't materialise an empty settings file the user never had (e.g. uninstall
        // on a machine that never ran Claude Code).
        if !fileExists && updated.isEmpty {
            print("no AgentPets hooks to \(install ? "install" : "remove")")
            return
        }

        // Place a stable copy of the CLI so the hook keeps resolving if this project
        // directory is later moved, renamed, or cleaned (`swift package clean`).
        if install {
            do {
                try installStableBinary()
            } catch {
                throw CLIError.server(
                    "failed to install agent-pets binary to \(stableBinURL.path): \(error.localizedDescription)")
            }
        }

        try FileManager.default.createDirectory(
            at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fileExists {
            let backup = settingsURL.appendingPathExtension("agentpets.bak")
            try? FileManager.default.removeItem(at: backup)
            // Fail loudly if the backup can't be written — a missing safety net is
            // more dangerous than aborting the edit.
            try FileManager.default.copyItem(at: settingsURL, to: backup)
        }
        try output.write(to: settingsURL, options: .atomic)
        print("\(install ? "installed" : "uninstalled") AgentPets hooks in \(settingsURL.path)")
    }

    /// Stable, project-independent location the CLI is copied to during install-hooks.
    /// Lives beside the app's config so it survives moving or rebuilding this source tree —
    /// the Claude Code hook keeps resolving even if the project directory is relocated.
    private var stableBinURL: URL {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/AgentPets/bin/agent-pets")
    }

    /// Copy the currently-running executable to `stableBinURL` and mark it executable, so the
    /// installed hook never points into a movable build directory. No-op if we are already
    /// running the stable copy.
    private func installStableBinary() throws {
        let invoked = ProcessInfo.processInfo.arguments.first ?? "agent-pets"
        let source = URL(fileURLWithPath: invoked).resolvingSymlinksInPath().standardizedFileURL
        let dest = stableBinURL.standardizedFileURL
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if source.path != dest.path {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: source, to: dest)
        }
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path)
    }

    /// The command Claude Code will run for each hook event. Points at the stable installed
    /// copy (see `stableBinURL`) so it works regardless of the user's PATH or where this
    /// project lives on disk.
    private func hookInstallCommand() -> String {
        // Shell-quote: the stable path lives under "Application Support", which contains a
        // space. Claude Code runs hook commands through a shell, so an unquoted path is split
        // on the space and fails with exit 127 (pet never spawns). Single-quote and escape any
        // embedded single quotes so the whole path stays one argument.
        let path = stableBinURL.standardizedFileURL.path
        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)' hook"
    }

    private func parseState(_ raw: String) throws -> AgentPetState {
        guard let state = AgentPetState(rawValue: raw) else {
            throw CLIError.invalidState("invalid state: \(raw)")
        }
        return state
    }

    private func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else {
            return nil
        }
        return args[index + 1]
    }

    private func get<T: Decodable>(path: String) async throws -> T {
        let (data, response) = try await send(URLRequest(url: url(path: path)))
        try validate(response: response, data: data)
        return try JSONCoding.decoder.decode(T.self, from: data)
    }

    @discardableResult
    private func post<T: Encodable, U: Decodable>(path: String, body: T) async throws -> U {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONCoding.encoder.encode(body)
        let (data, response) = try await send(request)
        try validate(response: response, data: data)
        return try JSONCoding.decoder.decode(U.self, from: data)
    }

    private func post<T: Encodable>(path: String, body: T) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONCoding.encoder.encode(body)
        let (data, response) = try await send(request)
        try validate(response: response, data: data)
    }

    private func postEmpty(path: String) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        let (data, response) = try await send(request)
        try validate(response: response, data: data)
    }

    private func delete(path: String) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "DELETE"
        let (data, response) = try await send(request)
        try validate(response: response, data: data)
    }

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.isConnectionFailure {
            throw CLIError.server("AgentPets API is not running. Launch it with ./script/build_and_run.sh first.")
        }
    }

    private func url(path: String) -> URL {
        URL(string: path, relativeTo: baseURL)!
    }

    private func escapedPathComponent(_ value: String) throws -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        guard let escaped = value.addingPercentEncoding(withAllowedCharacters: allowed) else {
            throw CLIError.usage("invalid id: \(value)")
        }
        return escaped
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            if let error = try? JSONCoding.decoder.decode(APIErrorResponse.self, from: data) {
                throw CLIError.server(error.error)
            }
            throw CLIError.server("AgentPets API returned HTTP \(http.statusCode)")
        }
    }

    static let usage = """
    usage:
      agent-pets spawn [--id id] [--name name] [--project path] [--state state] [--appearance id] [--tool id]
      agent-pets set <id> <state> [--message text]
      agent-pets scale <id> <value>
      agent-pets remove <id>
      agent-pets run [--id id] [--name name] [--project path] [--appearance id] [--tool id] [--coarse] -- <command> [args...]
      agent-pets lineup [--edge right|left|top|bottom] [--spacing points]
      agent-pets demo
      agent-pets list
      agent-pets hook                       (reads a Claude Code hook event as JSON on stdin)
      agent-pets install-hooks [--project] [--dry-run]
      agent-pets uninstall-hooks [--project] [--dry-run]
    """
}

private func writeStandardError(_ message: String) {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
}

private extension URLError {
    var isConnectionFailure: Bool {
        switch code {
        case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet, .timedOut:
            return true
        default:
            return false
        }
    }
}

do {
    let exitCode = try await AgentPetsCLI().run(arguments: Array(CommandLine.arguments.dropFirst()))
    exit(exitCode)
} catch {
    writeStandardError("\(error)")
    exit(1)
}
