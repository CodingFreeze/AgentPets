import Foundation

public struct PetAnimationClip: Equatable, Sendable {
    public var file: String
    public var frames: Int
    public var fps: Double
    public var loop: Bool
    public var frameWidth: Int
    public var frameHeight: Int

    public init(
        file: String,
        frames: Int,
        fps: Double,
        loop: Bool,
        frameWidth: Int,
        frameHeight: Int
    ) {
        self.file = file
        self.frames = max(frames, 1)
        self.fps = fps > 0 ? fps : 1
        self.loop = loop
        self.frameWidth = frameWidth
        self.frameHeight = frameHeight
    }
}

public struct PetAnimationManifest: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case appearanceId
        case displayName
        case frameWidth
        case frameHeight
        case scale
        case defaultClip
        case clips
    }

    public var appearanceId: String
    public var displayName: String
    public var frameWidth: Int
    public var frameHeight: Int
    public var scale: Double
    public var defaultClip: String
    public var clips: [String: PetAnimationClipDefinition]

    public init(
        appearanceId: String,
        displayName: String,
        frameWidth: Int,
        frameHeight: Int,
        scale: Double = 3,
        defaultClip: String = AgentPetState.idle.rawValue,
        clips: [String: PetAnimationClipDefinition]
    ) {
        self.appearanceId = appearanceId
        self.displayName = displayName
        self.frameWidth = frameWidth
        self.frameHeight = frameHeight
        self.scale = scale
        self.defaultClip = defaultClip
        self.clips = clips
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appearanceId = try container.decode(String.self, forKey: .appearanceId)
        displayName = try container.decode(String.self, forKey: .displayName)
        frameWidth = try container.decode(Int.self, forKey: .frameWidth)
        frameHeight = try container.decode(Int.self, forKey: .frameHeight)
        scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 3
        defaultClip = try container.decodeIfPresent(String.self, forKey: .defaultClip) ?? AgentPetState.idle.rawValue
        clips = try container.decode([String: PetAnimationClipDefinition].self, forKey: .clips)
    }

    public func clip(for state: AgentPetState) -> PetAnimationClip? {
        clip(forStateKey: state.rawValue)
    }

    public func clip(forStateKey stateKey: String) -> PetAnimationClip? {
        let definition = clips[stateKey] ?? clips[defaultClip]
        guard let definition else {
            return nil
        }

        return PetAnimationClip(
            file: definition.file,
            frames: definition.frames,
            fps: definition.fps,
            loop: definition.loop,
            frameWidth: frameWidth,
            frameHeight: frameHeight
        )
    }
}

public struct PetAnimationClipDefinition: Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case file
        case frames
        case fps
        case loop
    }

    public var file: String
    public var frames: Int
    public var fps: Double
    public var loop: Bool

    public init(file: String, frames: Int, fps: Double, loop: Bool = true) {
        self.file = file
        self.frames = frames
        self.fps = fps
        self.loop = loop
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        file = try container.decode(String.self, forKey: .file)
        frames = try container.decode(Int.self, forKey: .frames)
        fps = try container.decode(Double.self, forKey: .fps)
        loop = try container.decodeIfPresent(Bool.self, forKey: .loop) ?? true
    }
}
