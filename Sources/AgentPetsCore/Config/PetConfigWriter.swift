import Foundation

public enum PetConfigWriter {
    public static func write(_ config: AgentPetsConfig, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }

    /// Writes the global config to the default Application Support location.
    public static func writeGlobal(_ config: AgentPetsConfig) throws {
        try write(config, to: PetConfigLoader.applicationSupportLoader().globalConfigURL)
    }
}
