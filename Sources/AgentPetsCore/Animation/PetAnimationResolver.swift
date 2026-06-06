import Foundation

public enum PetAnimationResolver {
    public static func clip(for state: AgentPetState, in manifest: PetAnimationManifest) -> PetAnimationClip? {
        manifest.clip(for: state)
    }
}
