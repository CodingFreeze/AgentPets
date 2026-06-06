import Foundation
import CryptoKit

/// Maps a working directory to the pet id that owns it. One small JSON file per cwd
/// (filename = SHA256 of the cwd) so concurrent sessions never clobber each other.
public struct SessionRegistry {
    public let directory: URL
    private let fileManager: FileManager

    public init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    /// Default: ~/Library/Application Support/AgentPets/sessions
    public static func applicationSupportRegistry() -> SessionRegistry {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return SessionRegistry(directory: base.appendingPathComponent("AgentPets/sessions"))
    }

    public func register(petId: String, cwd: String) {
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = ["petId": petId, "cwd": cwd]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        try? data.write(to: fileURL(forCwd: cwd), options: .atomic)
    }

    /// Removes the registry entry for `cwd`. When `petId` is given, the entry is removed only
    /// if it still belongs to that pet — so when two sessions run in the same directory, the
    /// first to end can't delete the survivor's registration. Passing nil removes unconditionally.
    public func unregister(cwd: String, petId: String? = nil) {
        if let petId, let current = self.petId(forCwd: cwd), current != petId {
            return // a newer session owns this cwd; leave its entry intact
        }
        try? fileManager.removeItem(at: fileURL(forCwd: cwd))
    }

    public func petId(forCwd cwd: String) -> String? {
        guard let data = try? Data(contentsOf: fileURL(forCwd: cwd)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return nil
        }
        return object["petId"]
    }

    private func fileURL(forCwd cwd: String) -> URL {
        // Normalize so the hook driver (which writes Claude Code's cwd) and the MCP
        // server (which reads its own currentDirectoryPath) resolve to the same file
        // even when one path is symlinked (e.g. /tmp vs /private/tmp on macOS).
        let normalized = URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path
        let digest = SHA256.hash(data: Data(normalized.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(name).json")
    }
}
