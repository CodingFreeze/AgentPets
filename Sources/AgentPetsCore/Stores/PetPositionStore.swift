import Foundation

public protocol PetPositionPersisting {
    func position(for id: String) -> PetPosition?
    func save(position: PetPosition, for id: String)
}

public final class JSONPetPositionStore: PetPositionPersisting {
    private let fileURL: URL
    private let fileManager: FileManager

    public init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    public static func applicationSupportStore(
        fileManager: FileManager = .default
    ) -> JSONPetPositionStore {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return JSONPetPositionStore(
            fileURL: baseURL
                .appendingPathComponent("AgentPets", isDirectory: true)
                .appendingPathComponent("positions.json"),
            fileManager: fileManager
        )
    }

    public func position(for id: String) -> PetPosition? {
        loadPositions()[id]
    }

    public func save(position: PetPosition, for id: String) {
        var positions = loadPositions()
        positions[id] = position
        savePositions(positions)
    }

    private func loadPositions() -> [String: PetPosition] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return [:]
        }
        return (try? JSONCoding.decoder.decode([String: PetPosition].self, from: data)) ?? [:]
    }

    private func savePositions(_ positions: [String: PetPosition]) {
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONCoding.encoder.encode(positions)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Position persistence is best-effort; pet state remains authoritative in memory.
        }
    }
}
