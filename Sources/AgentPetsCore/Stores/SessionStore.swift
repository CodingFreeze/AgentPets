import Foundation

public final class SessionStore {
    public typealias DateProvider = () -> Date

    private var sessionsById: [String: PetSession]
    private let dateProvider: DateProvider
    private let positionStore: PetPositionPersisting?

    public init(
        sessions: [PetSession] = [],
        positionStore: PetPositionPersisting? = nil,
        dateProvider: @escaping DateProvider = Date.init
    ) {
        self.sessionsById = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        self.positionStore = positionStore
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
        initialState: AgentPetState = .idle,
        appearanceId: String = PetAppearance.defaultId,
        tool: String = AgentTool.claudeCode.rawValue,
        soundEnabled: Bool? = nil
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
            position: sessionsById[id]?.position ?? positionStore?.position(for: id),
            appearanceId: appearanceId,
            tool: tool,
            soundEnabled: soundEnabled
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
    public func updateAppearance(id: String, appearanceId: String) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.appearanceId = appearanceId
        session.updatedAt = dateProvider()
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func updatePosition(id: String, position: PetPosition, persist: Bool = true) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.position = position
        session.updatedAt = dateProvider()
        sessionsById[id] = session
        if persist {
            positionStore?.save(position: position, for: id)
        }
        return session
    }

    @discardableResult
    public func markEnded(id: String) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        let now = dateProvider()
        session.state = .done
        session.endedAt = now
        session.updatedAt = now
        sessionsById[id] = session
        return session
    }

    public static let scaleRange: ClosedRange<Double> = 0.7...1.6

    @discardableResult public func rename(id: String, name: String) -> PetSession? {
        mutate(id) { $0.name = name }
    }

    @discardableResult public func updateTool(id: String, tool: String) -> PetSession? {
        mutate(id) { $0.tool = tool }
    }

    @discardableResult public func updateScale(id: String, scale: Double) -> PetSession? {
        let clamped = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
        return mutate(id) { $0.scale = clamped }
    }

    @discardableResult public func setSound(id: String, enabled: Bool?) -> PetSession? {
        mutate(id) { $0.soundEnabled = enabled }
    }

    private func mutate(_ id: String, _ block: (inout PetSession) -> Void) -> PetSession? {
        guard var s = sessionsById[id] else { return nil }
        block(&s)
        s.updatedAt = dateProvider()
        sessionsById[id] = s
        return s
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
