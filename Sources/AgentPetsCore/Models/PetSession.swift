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
    public var id: String
    public var name: String
    public var projectPath: String?
    public var state: AgentPetState
    public var createdAt: Date
    public var updatedAt: Date
    public var lastMessage: String?
    public var colorIndex: Int
    public var position: PetPosition?

    public init(
        id: String,
        name: String,
        projectPath: String? = nil,
        state: AgentPetState = .idle,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastMessage: String? = nil,
        colorIndex: Int = 0,
        position: PetPosition? = nil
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
            lhs.position == rhs.position
    }
}

private extension Date {
    func isNearlyEqual(to other: Date) -> Bool {
        abs(timeIntervalSince(other)) < 0.001
    }
}
