import Foundation

/// Fully-resolved per-pet configuration produced by `PetConfigResolver`.
public struct PetSpawnConfig: Equatable, Sendable {
    public var appearanceId: String
    public var stateDepth: StateDepth
    public var soundEnabled: Bool
    public var tool: AgentTool

    public init(appearanceId: String, stateDepth: StateDepth, soundEnabled: Bool, tool: AgentTool) {
        self.appearanceId = appearanceId
        self.stateDepth = stateDepth
        self.soundEnabled = soundEnabled
        self.tool = tool
    }
}

/// Per-tool defaults inside the global config file.
public struct PetToolDefault: Codable, Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
    }
}

/// Global config file (`~/Library/Application Support/AgentPets/config.json`). All optional.
public struct AgentPetsConfig: Codable, Equatable, Sendable {
    public var defaultAppearance: String?
    public var defaultStateDepth: StateDepth?
    public var sound: Bool?
    public var doneLingerSeconds: Double?
    public var longRunningThresholdSeconds: Double?
    public var toolDefaults: [String: PetToolDefault]
    public var rotateAppearances: Bool?

    private enum CodingKeys: String, CodingKey {
        case defaultAppearance, defaultStateDepth, sound
        case doneLingerSeconds, longRunningThresholdSeconds, toolDefaults, rotateAppearances
    }

    public init(
        defaultAppearance: String? = nil,
        defaultStateDepth: StateDepth? = nil,
        sound: Bool? = nil,
        doneLingerSeconds: Double? = nil,
        longRunningThresholdSeconds: Double? = nil,
        toolDefaults: [String: PetToolDefault] = [:],
        rotateAppearances: Bool? = nil
    ) {
        self.defaultAppearance = defaultAppearance
        self.defaultStateDepth = defaultStateDepth
        self.sound = sound
        self.doneLingerSeconds = doneLingerSeconds
        self.longRunningThresholdSeconds = longRunningThresholdSeconds
        self.toolDefaults = toolDefaults
        self.rotateAppearances = rotateAppearances
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultAppearance = try c.decodeIfPresent(String.self, forKey: .defaultAppearance)
        defaultStateDepth = try c.decodeIfPresent(StateDepth.self, forKey: .defaultStateDepth)
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound)
        doneLingerSeconds = try c.decodeIfPresent(Double.self, forKey: .doneLingerSeconds)
        longRunningThresholdSeconds = try c.decodeIfPresent(Double.self, forKey: .longRunningThresholdSeconds)
        toolDefaults = try c.decodeIfPresent([String: PetToolDefault].self, forKey: .toolDefaults) ?? [:]
        rotateAppearances = try c.decodeIfPresent(Bool.self, forKey: .rotateAppearances)
    }
}

/// Project config file (`.agentpets.json`). All optional.
public struct ProjectPetConfig: Codable, Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?
    public var sound: Bool?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil, sound: Bool? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
        self.sound = sound
    }
}

/// Highest-precedence explicit overrides from a wrapper flag or hook env var.
public struct PetConfigOverrides: Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?
    public var sound: Bool?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil, sound: Bool? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
        self.sound = sound
    }
}
