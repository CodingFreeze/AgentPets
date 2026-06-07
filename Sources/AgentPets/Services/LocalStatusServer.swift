import Foundation
import Network
import AgentPetsCore

@MainActor
final class LocalStatusServer {
    private let store: SessionStore
    private let audioManager: AudioManager?
    private var listener: NWListener?
    private let port: NWEndpoint.Port

    init(store: SessionStore, audioManager: AudioManager? = nil, port: UInt16 = 47771) {
        self.store = store
        self.audioManager = audioManager
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(
            host: .ipv4(IPv4Address("127.0.0.1")!),
            port: port
        )

        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self else { return }
                connection.start(queue: .main)
                self.receive(on: connection)
            }
        }
        listener.start(queue: .main)
        self.listener = listener
        NSLog("AgentPets API listening on http://127.0.0.1:\(port)")
        print("AgentPets API listening on http://127.0.0.1:\(port)")
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func receive(on connection: NWConnection, buffer: Data = Data()) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self else { return }

                if error != nil {
                    connection.cancel()
                    return
                }

                var nextBuffer = buffer
                if let data {
                    nextBuffer.append(data)
                }

                if let request = HTTPRequest(data: nextBuffer) {
                    let response = self.handle(request: request)
                    connection.send(content: response, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                } else if isComplete {
                    let response = HTTPResponse(
                        status: 400,
                        body: APIErrorResponse(error: "invalid HTTP request")
                    ).data
                    connection.send(content: response, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                } else {
                    self.receive(on: connection, buffer: nextBuffer)
                }
            }
        }
    }

    private func handle(request: HTTPRequest) -> Data {
        do {
            switch (request.method, request.path) {
            case ("GET", "/v1/pets"):
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            case ("POST", "/v1/pets"):
                let body = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: request.body)
                let resolvedId = body.id ?? UUID().uuidString
                // On a re-spawn of an existing pet, preserve its tool/appearance when
                // the request omits them, rather than silently resetting to defaults.
                let existing = store.session(id: resolvedId)
                let pet = store.spawn(
                    id: resolvedId,
                    name: body.name,
                    projectPath: body.projectPath,
                    initialState: body.state ?? .idle,
                    appearanceId: body.appearanceId ?? existing?.appearanceId ?? PetAppearance.defaultId,
                    tool: body.tool ?? existing?.tool ?? AgentTool.claudeCode.rawValue,
                    soundEnabled: body.soundEnabled ?? existing?.soundEnabled
                )
                notifyStoreChanged()
                return HTTPResponse(status: 200, body: pet).data

            case ("POST", let path) where path.hasPrefix("/v1/pets/") && path.hasSuffix("/state"):
                guard let id = petId(from: path, suffix: "/state") else {
                    return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid pet id")).data
                }
                let body = try JSONCoding.decoder.decode(UpdatePetStateRequest.self, from: request.body)
                let oldSession = store.session(id: id)
                let oldState = oldSession?.state
                guard let pet = store.updateState(id: id, state: body.state, message: body.message) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \(id)")).data
                }
                // Pass the per-pet soundEnabled override so AudioManager can
                // honour an explicit pet-level mute/unmute independently of the
                // global isMuted flag.  nil = inherit global config.
                audioManager?.playTransition(from: oldState, to: body.state, soundEnabled: oldSession?.soundEnabled)
                notifyStoreChanged()
                return HTTPResponse(status: 200, body: pet).data

            case ("POST", let path) where path.hasPrefix("/v1/pets/") && path.hasSuffix("/appearance"):
                guard let id = petId(from: path, suffix: "/appearance") else {
                    return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid pet id")).data
                }
                let body = try JSONCoding.decoder.decode(UpdatePetAppearanceRequest.self, from: request.body)
                guard let pet = store.updateAppearance(id: id, appearanceId: PetAppearance.resolved(for: body.appearanceId)) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \(id)")).data
                }
                notifyStoreChanged()
                return HTTPResponse(status: 200, body: pet).data

            case ("POST", let path) where path.hasPrefix("/v1/pets/") && path.hasSuffix("/scale"):
                guard let id = petId(from: path, suffix: "/scale") else {
                    return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid pet id")).data
                }
                let body = try JSONCoding.decoder.decode(UpdatePetScaleRequest.self, from: request.body)
                guard let pet = store.updateScale(id: id, scale: body.scale) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \(id)")).data
                }
                notifyStoreChanged()
                return HTTPResponse(status: 200, body: pet).data

            case ("POST", let path) where path.hasPrefix("/v1/pets/") && path.hasSuffix("/end"):
                guard let id = petId(from: path, suffix: "/end") else {
                    return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid pet id")).data
                }
                guard let pet = store.markEnded(id: id) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \(id)")).data
                }
                notifyStoreChanged()
                return HTTPResponse(status: 200, body: pet).data

            case ("DELETE", let path) where path.hasPrefix("/v1/pets/"):
                guard let id = petId(from: path) else {
                    return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid pet id")).data
                }
                guard store.remove(id: id) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \(id)")).data
                }
                notifyStoreChanged()
                return HTTPResponse(status: 204, rawBody: Data()).data

            case ("POST", "/v1/layout/lineup"):
                let lineupRequest = try JSONCoding.decoder.decode(LineupRequest.self, from: request.body)
                NotificationCenter.default.post(name: .agentPetsLineupRequested, object: lineupRequest)
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            case ("POST", "/v1/demo"):
                NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            default:
                return HTTPResponse(status: 404, body: APIErrorResponse(error: "route not found")).data
            }
        } catch {
            return HTTPResponse(status: 400, body: APIErrorResponse(error: String(describing: error))).data
        }
    }

    private func notifyStoreChanged() {
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }

    private func petId(from path: String, suffix: String = "") -> String? {
        let prefix = "/v1/pets/"
        guard path.hasPrefix(prefix), path.hasSuffix(suffix) else { return nil }

        let withoutPrefix = path.dropFirst(prefix.count)
        let rawId = suffix.isEmpty ? String(withoutPrefix) : String(withoutPrefix.dropLast(suffix.count))
        guard !rawId.isEmpty else { return nil }
        return rawId.removingPercentEncoding ?? rawId
    }
}

private struct HTTPRequest {
    var method: String
    var path: String
    var body: Data

    init?(data: Data) {
        let separator = Data("\r\n\r\n".utf8)
        guard let separatorRange = data.range(of: separator),
              let headerText = String(data: data[..<separatorRange.lowerBound], encoding: .utf8) else {
            return nil
        }

        let lines = headerText.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else { return nil }

        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        var contentLength = 0
        for line in lines.dropFirst() {
            let header = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            if header.count == 2 && header[0].lowercased() == "content-length" {
                contentLength = Int(header[1]) ?? 0
            }
        }

        let bodyStart = separatorRange.upperBound
        guard data.count >= bodyStart + contentLength else {
            return nil
        }

        self.method = String(parts[0])
        self.path = String(parts[1]).components(separatedBy: "?")[0]
        self.body = data[bodyStart..<(bodyStart + contentLength)]
    }
}

private struct HTTPResponse {
    var status: Int
    var rawBody: Data

    init<T: Encodable>(status: Int, body: T) {
        self.status = status
        self.rawBody = (try? JSONCoding.encoder.encode(body)) ?? Data()
    }

    init(status: Int, rawBody: Data) {
        self.status = status
        self.rawBody = rawBody
    }

    var data: Data {
        let statusText: String
        switch status {
        case 200: statusText = "OK"
        case 204: statusText = "No Content"
        case 400: statusText = "Bad Request"
        case 404: statusText = "Not Found"
        default: statusText = "OK"
        }

        var header = "HTTP/1.1 \(status) \(statusText)\r\n"
        if !rawBody.isEmpty {
            header += "Content-Type: application/json\r\n"
        }
        header += "Content-Length: \(rawBody.count)\r\n"
        header += "Connection: close\r\n"
        header += "\r\n"
        return Data(header.utf8) + rawBody
    }
}
