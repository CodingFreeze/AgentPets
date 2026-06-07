import Foundation
import AgentPetsCore

// MARK: - MCP stdio server (newline-delimited JSON-RPC).
//
// Reads one complete JSON-RPC object per line from stdin and writes one JSON object
// per line to stdout. Exposes two tools, `set_status` and `set_pet`, which resolve the
// target pet (AGENTPETS_PET_ID > registry-by-cwd) and POST to the local AgentPets API.
//
// Robustness contract: a single bad request NEVER throws out of the handler and NEVER
// exits nonzero. Unparseable lines are skipped. Failures become `isError` tool results.

let baseURL = URL(string: "http://127.0.0.1:47771")!
let protocolVersion = "2024-11-05"

// MARK: Output

func emit(_ object: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: object),
          let line = String(data: data, encoding: .utf8) else { return }
    print(line)
    fflush(stdout)
}

func respond(id: Any, result: [String: Any]) {
    emit(["jsonrpc": "2.0", "id": id, "result": result])
}

func respond(id: Any, errorCode: Int, message: String) {
    emit(["jsonrpc": "2.0", "id": id, "error": ["code": errorCode, "message": message]])
}

// MARK: Tool schemas

func toolSchemas() -> [[String: Any]] {
    let states = AgentPetState.allCases.map { $0.rawValue }
    let setStatus: [String: Any] = [
        "name": "set_status",
        "description": "Set the current status of the agent's pet.",
        "inputSchema": [
            "type": "object",
            "properties": [
                "state": ["type": "string", "enum": states, "description": "The pet's status."],
                "message": ["type": "string", "description": "Optional short message describing the activity."]
            ],
            "required": ["state"]
        ]
    ]
    let setPet: [String: Any] = [
        "name": "set_pet",
        "description": "Set the appearance of the agent's pet.",
        "inputSchema": [
            "type": "object",
            "properties": [
                "appearance": ["type": "string", "description": "Pet appearance id from the roster, e.g. fox, wolf, bear, rabbit (unknown ids fall back to the default)."]
            ],
            "required": ["appearance"]
        ]
    ]
    return [setStatus, setPet]
}

// MARK: Pet resolution

func resolvePetId() -> String? {
    MCPPetIdResolver.resolve(
        env: ProcessInfo.processInfo.environment,
        currentDirectoryPath: FileManager.default.currentDirectoryPath,
        registryLookup: { SessionRegistry.applicationSupportRegistry().petId(forCwd: $0) }
    )
}

// MARK: API POST (synchronous with timeout; connection failures swallowed)

enum APIPostError: Error { case unreachable }

func escapedPathComponent(_ value: String) -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/?#")
    return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
}

func post(path: String, body: Data) throws {
    var request = URLRequest(url: URL(string: path, relativeTo: baseURL)!, timeoutInterval: 1.5)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = body

    let semaphore = DispatchSemaphore(value: 0)
    var failed = false
    let task = URLSession.shared.dataTask(with: request) { _, response, error in
        if error != nil {
            failed = true
        } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            failed = true
        }
        semaphore.signal()
    }
    task.resume()
    // The URLSession 1.5 s timeout is the real bound; the 5 s semaphore wait + task.cancel()
    // is a backstop that guarantees the completion handler fires and the semaphore is signaled,
    // so this can never hang.
    if semaphore.wait(timeout: .now() + 5.0) == .timedOut {
        task.cancel()
        throw APIPostError.unreachable
    }
    if failed { throw APIPostError.unreachable }
}

func execute(_ plan: MCPPlan) throws {
    switch plan {
    case let .updateState(petId, state, message):
        let body = try JSONCoding.encoder.encode(UpdatePetStateRequest(state: state, message: message))
        try post(path: "/v1/pets/\(escapedPathComponent(petId))/state", body: body)
    case let .updateAppearance(petId, appearanceId):
        let body = try JSONCoding.encoder.encode(UpdatePetAppearanceRequest(appearanceId: appearanceId))
        try post(path: "/v1/pets/\(escapedPathComponent(petId))/appearance", body: body)
    }
}

// MARK: tools/call

func toolResult(text: String, isError: Bool = false) -> [String: Any] {
    var result: [String: Any] = ["content": [["type": "text", "text": text]]]
    if isError { result["isError"] = true }
    return result
}

func handleToolsCall(params: [String: Any]) -> [String: Any] {
    guard let name = params["name"] as? String else {
        return toolResult(text: "missing tool name", isError: true)
    }
    var args: [String: String] = [:]
    if let raw = params["arguments"] as? [String: Any] {
        for (key, value) in raw {
            if let s = value as? String {
                args[key] = s
            } else if let n = value as? NSNumber {
                // Stringify JSON numbers/bools so a numeric state produces a clear
                // badArguments("state=3") error rather than appearing as a missing key.
                args[key] = n.stringValue
            }
            // NSNull, arrays, and dicts are non-scalar; drop them silently.
        }
    }
    do {
        let plan = try MCPToolPlanner.plan(tool: name, arguments: args, petId: resolvePetId())
        try execute(plan)
        switch plan {
        case let .updateState(petId, state, _):
            return toolResult(text: "Set \(petId) status to \(state.rawValue).")
        case let .updateAppearance(petId, appearanceId):
            return toolResult(text: "Set \(petId) appearance to \(appearanceId).")
        }
    } catch MCPToolError.noPet {
        return toolResult(text: "No pet resolved for this session (set AGENTPETS_PET_ID or run inside a registered session cwd).", isError: true)
    } catch let MCPToolError.badArguments(detail) {
        return toolResult(text: "Invalid arguments: \(detail).", isError: true)
    } catch let MCPToolError.unknownTool(tool) {
        return toolResult(text: "Unknown tool: \(tool).", isError: true)
    } catch APIPostError.unreachable {
        return toolResult(text: "AgentPets API is not reachable on 127.0.0.1:47771.", isError: true)
    } catch {
        return toolResult(text: "Unexpected error: \(error).", isError: true)
    }
}

// MARK: Dispatch

func handle(_ message: [String: Any]) {
    let method = message["method"] as? String ?? ""
    let id = message["id"]

    // Notifications (no id) get no response.
    if method.hasPrefix("notifications/") { return }

    switch method {
    case "initialize":
        guard let id else { return }
        respond(id: id, result: [
            "protocolVersion": protocolVersion,
            "serverInfo": ["name": "agent-pets", "version": "0.1.0"],
            "capabilities": ["tools": [String: Any]()]
        ])
    case "tools/list":
        guard let id else { return }
        respond(id: id, result: ["tools": toolSchemas()])
    case "tools/call":
        guard let id else { return }
        let params = message["params"] as? [String: Any] ?? [:]
        respond(id: id, result: handleToolsCall(params: params))
    default:
        guard let id else { return }
        respond(id: id, errorCode: -32601, message: "method not found")
    }
}

// MARK: Run loop
// Requests are processed strictly serially (one blocking POST at a time) — acceptable for a localhost set-status server.

while let line = readLine(strippingNewline: true) {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    if trimmed.isEmpty { continue }
    guard let data = trimmed.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        continue
    }
    handle(object)
}
