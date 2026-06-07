import Foundation

public struct PetPosition: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct PetSession: Codable, Identifiable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case projectPath
        case state
        case createdAt
        case updatedAt
        case lastMessage
        case colorIndex
        case position
        case appearanceId
        case tool
        case endedAt
        case scale
        case soundEnabled
    }

    public var id: String
    public var name: String
    public var projectPath: String?
    public var state: AgentPetState
    public var createdAt: Date
    public var updatedAt: Date
    public var lastMessage: String?
    public var colorIndex: Int
    public var position: PetPosition?
    public var appearanceId: String
    public var tool: String
    public var endedAt: Date?
    public var scale: Double
    public var soundEnabled: Bool?

    public init(
        id: String,
        name: String,
        projectPath: String? = nil,
        state: AgentPetState = .idle,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastMessage: String? = nil,
        colorIndex: Int = 0,
        position: PetPosition? = nil,
        appearanceId: String = PetAppearance.defaultId,
        tool: String = AgentTool.claudeCode.rawValue,
        endedAt: Date? = nil,
        scale: Double = 1.0,
        soundEnabled: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.projectPath = projectPath
        self.state = state
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastMessage = lastMessage
        self.colorIndex = colorIndex
        self.position = position
        self.appearanceId = appearanceId
        self.tool = tool
        self.endedAt = endedAt
        self.scale = scale
        self.soundEnabled = soundEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        projectPath = try container.decodeIfPresent(String.self, forKey: .projectPath)
        state = try container.decode(AgentPetState.self, forKey: .state)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        lastMessage = try container.decodeIfPresent(String.self, forKey: .lastMessage)
        colorIndex = try container.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        position = try container.decodeIfPresent(PetPosition.self, forKey: .position)
        appearanceId = try container.decodeIfPresent(String.self, forKey: .appearanceId) ?? PetAppearance.defaultId
        tool = try container.decodeIfPresent(String.self, forKey: .tool) ?? AgentTool.claudeCode.rawValue
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.0
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(projectPath, forKey: .projectPath)
        try container.encode(state, forKey: .state)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(lastMessage, forKey: .lastMessage)
        try container.encode(colorIndex, forKey: .colorIndex)
        try container.encodeIfPresent(position, forKey: .position)
        try container.encode(appearanceId, forKey: .appearanceId)
        try container.encode(tool, forKey: .tool)
        try container.encodeIfPresent(endedAt, forKey: .endedAt)
        try container.encode(scale, forKey: .scale)
        try container.encodeIfPresent(soundEnabled, forKey: .soundEnabled)
    }

    public static func == (lhs: PetSession, rhs: PetSession) -> Bool {
        lhs.id == rhs.id &&
            lhs.name == rhs.name &&
            lhs.projectPath == rhs.projectPath &&
            lhs.state == rhs.state &&
            lhs.createdAt.isNearlyEqual(to: rhs.createdAt) &&
            lhs.updatedAt.isNearlyEqual(to: rhs.updatedAt) &&
            lhs.lastMessage == rhs.lastMessage &&
            lhs.colorIndex == rhs.colorIndex &&
            lhs.position == rhs.position &&
            lhs.appearanceId == rhs.appearanceId &&
            lhs.tool == rhs.tool &&
            Date.isNearlyEqual(lhs.endedAt, rhs.endedAt) &&
            lhs.scale == rhs.scale &&
            lhs.soundEnabled == rhs.soundEnabled
    }
}

private extension Date {
    func isNearlyEqual(to other: Date) -> Bool {
        abs(timeIntervalSince(other)) < 0.001
    }

    static func isNearlyEqual(_ lhs: Date?, _ rhs: Date?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (l?, r?): return l.isNearlyEqual(to: r)
        default: return false
        }
    }
}
