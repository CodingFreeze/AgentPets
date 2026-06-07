import Foundation

public struct SpawnPetRequest: Codable, Equatable, Sendable {
    public var id: String?
    public var name: String
    public var projectPath: String?
    public var state: AgentPetState?
    public var appearanceId: String?
    public var tool: String?
    public var soundEnabled: Bool?

    public init(
        id: String? = nil,
        name: String,
        projectPath: String? = nil,
        state: AgentPetState? = nil,
        appearanceId: String? = nil,
        tool: String? = nil,
        soundEnabled: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.projectPath = projectPath
        self.state = state
        self.appearanceId = appearanceId
        self.tool = tool
        self.soundEnabled = soundEnabled
    }
}

public struct UpdatePetStateRequest: Codable, Equatable, Sendable {
    public var state: AgentPetState
    public var message: String?

    public init(state: AgentPetState, message: String? = nil) {
        self.state = state
        self.message = message
    }
}

public struct UpdatePetAppearanceRequest: Codable, Equatable, Sendable {
    public var appearanceId: String

    public init(appearanceId: String) {
        self.appearanceId = appearanceId
    }
}

public struct UpdatePetScaleRequest: Codable, Equatable, Sendable {
    public var scale: Double

    public init(scale: Double) {
        self.scale = scale
    }
}

public struct PetsListResponse: Codable, Equatable, Sendable {
    public var pets: [PetSession]

    public init(pets: [PetSession]) {
        self.pets = pets
    }
}

public struct APIErrorResponse: Codable, Equatable, Sendable {
    public var error: String

    public init(error: String) {
        self.error = error
    }
}
