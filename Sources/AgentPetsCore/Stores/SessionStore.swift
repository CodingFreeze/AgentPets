import Foundation

public final class SessionStore {
    public typealias DateProvider = () -> Date

    private var sessionsById: [String: PetSession]
    private let dateProvider: DateProvider

    public init(
        sessions: [PetSession] = [],
        dateProvider: @escaping DateProvider = Date.init
    ) {
        self.sessionsById = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        self.dateProvider = dateProvider
    }

    public var sessions: [PetSession] {
        sessionsById.values.sorted { $0.createdAt < $1.createdAt }
    }

    @discardableResult
    public func spawn(
        id: String = UUID().uuidString,
        name: String,
        projectPath: String? = nil,
        initialState: AgentPetState = .idle
    ) -> PetSession {
        let now = dateProvider()
        let session = PetSession(
            id: id,
            name: name,
            projectPath: projectPath,
            state: initialState,
            createdAt: sessionsById[id]?.createdAt ?? now,
            updatedAt: now,
            lastMessage: nil,
            colorIndex: colorIndex(for: id),
            position: sessionsById[id]?.position
        )
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func updateState(
        id: String,
        state: AgentPetState,
        message: String? = nil
    ) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.state = state
        session.updatedAt = dateProvider()
        session.lastMessage = message
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func updatePosition(id: String, position: PetPosition) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.position = position
        session.updatedAt = dateProvider()
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func remove(id: String) -> Bool {
        sessionsById.removeValue(forKey: id) != nil
    }

    public func session(id: String) -> PetSession? {
        sessionsById[id]
    }

    private func colorIndex(for id: String) -> Int {
        let sum = id.unicodeScalars.reduce(0) { partial, scalar in
            partial + Int(scalar.value)
        }
        return sum % 8
    }
}
