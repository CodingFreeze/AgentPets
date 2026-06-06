import Foundation

public enum PetConfigResolver {
    public static func resolve(
        tool: AgentTool,
        overrides: PetConfigOverrides?,
        project: ProjectPetConfig?,
        global: AgentPetsConfig?
    ) -> PetSpawnConfig {
        let toolDefault = global?.toolDefaults[tool.rawValue]

        // Precedence: override > project > per-tool default > global catch-all default >
        // tool builtin. The per-tool default outranks the global default so that, e.g.,
        // "codex always gets a dog" holds even when a global defaultAppearance is set.
        let rawAppearance = overrides?.appearance
            ?? project?.appearance
            ?? toolDefault?.appearance
            ?? global?.defaultAppearance
            ?? tool.defaultAppearanceId

        let stateDepth = overrides?.stateDepth
            ?? project?.stateDepth
            ?? toolDefault?.stateDepth
            ?? global?.defaultStateDepth
            ?? tool.defaultStateDepth

        let soundEnabled = overrides?.sound
            ?? project?.sound
            ?? global?.sound
            ?? true

        return PetSpawnConfig(
            appearanceId: PetAppearance.resolved(for: rawAppearance),
            stateDepth: stateDepth,
            soundEnabled: soundEnabled,
            tool: tool
        )
    }
}
