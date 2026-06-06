import Foundation

/// Resolves which pet an MCP call targets. Pure: registry I/O is injected as a closure so
/// the resolution chain is unit-testable. Chain (first hit wins): explicit AGENTPETS_PET_ID
/// env > registry lookup by cwd (AGENTPETS_PET_CWD env ?? current directory).
public enum MCPPetIdResolver {
    public static func resolve(
        env: [String: String],
        currentDirectoryPath: String,
        registryLookup: (String) -> String?
    ) -> String? {
        if let explicit = env["AGENTPETS_PET_ID"], !explicit.isEmpty { return explicit }
        let cwd = env["AGENTPETS_PET_CWD"] ?? currentDirectoryPath
        return registryLookup(cwd)
    }
}
