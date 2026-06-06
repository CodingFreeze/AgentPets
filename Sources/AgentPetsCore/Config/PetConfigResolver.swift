import Foundation

public enum PetConfigResolver {
    public static func resolve(
        tool: AgentTool,
        overrides: PetConfigOverrides?,
        project: ProjectPetConfig?,
        global: AgentPetsConfig?
    ) -> PetSpawnConfig {
        let toolDefault = global?.toolDefaults[tool.rawValue]

        let rawAppearance = overrides?.appearance
            ?? project?.appearance
            ?? global?.defaultAppearance
            ?? toolDefault?.appearance
            ?? tool.defaultAppearanceId

        let stateDepth = overrides?.stateDepth
            ?? project?.stateDepth
            ?? global?.defaultStateDepth
            ?? toolDefault?.stateDepth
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
