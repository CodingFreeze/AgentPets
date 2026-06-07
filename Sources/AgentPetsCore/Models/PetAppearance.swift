import Foundation

/// Appearance ids are defined by the data-driven `PetRoster` (`roster.json`).
/// Legacy ids (e.g. the old `agent-cat` / `agent-dog`) and any unknown id
/// coerce to `defaultId` via `resolved(for:)`, keeping persisted sessions and
/// configs that reference retired ids renderable.
public enum PetAppearance {
    public static let defaultId = "fox"

    public static var knownIds: Set<String> { PetRoster.shared.ids }

    public static func isKnown(_ id: String) -> Bool {
        PetRoster.shared.contains(id)
    }

    public static func resolved(for id: String) -> String {
        isKnown(id) ? id : defaultId
    }
}
