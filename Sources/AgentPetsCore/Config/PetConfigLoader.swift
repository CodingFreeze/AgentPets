import Foundation

public struct PetConfigLoader {
    public let globalConfigURL: URL
    private let fileManager: FileManager

    public init(globalConfigURL: URL, fileManager: FileManager = .default) {
        self.globalConfigURL = globalConfigURL
        self.fileManager = fileManager
    }

    /// Default global location: ~/Library/Application Support/AgentPets/config.json
    public static func applicationSupportLoader() -> PetConfigLoader {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let url = base.appendingPathComponent("AgentPets/config.json")
        return PetConfigLoader(globalConfigURL: url)
    }

    public func loadGlobal() -> AgentPetsConfig? {
        decode(AgentPetsConfig.self, at: globalConfigURL)
    }

    public func loadProject(startingAt startPath: String) -> ProjectPetConfig? {
        var directory = URL(fileURLWithPath: startPath).standardizedFileURL
        while true {
            let candidate = directory.appendingPathComponent(".agentpets.json")
            if fileManager.fileExists(atPath: candidate.path),
               let config = decode(ProjectPetConfig.self, at: candidate) {
                return config
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { return nil } // reached filesystem root
            directory = parent
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
