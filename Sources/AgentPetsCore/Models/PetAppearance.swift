import Foundation

public enum PetAppearance {
    public static let defaultId = "agent-cat"

    public static let knownIds: Set<String> = [
        "agent-cat",
        "agent-dog"
    ]

    public static func isKnown(_ id: String) -> Bool {
        knownIds.contains(id)
    }

    public static func resolved(for id: String) -> String {
        isKnown(id) ? id : defaultId
    }
}
