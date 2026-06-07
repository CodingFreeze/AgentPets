import Foundation

public enum PetRosterCategory: String, Codable, CaseIterable, Sendable {
    case animal, creature, monster, object
    public var displayName: String {
        switch self {
        case .animal: return "Animals"; case .creature: return "Creatures"
        case .monster: return "Monsters"; case .object: return "Objects"
        }
    }
}

public struct PetRosterEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let category: PetRosterCategory
    public let icon: String
    public let attribution: String?
}

public final class PetRoster: @unchecked Sendable {
    public static let shared = PetRoster()
    public let entries: [PetRosterEntry]
    private let byId: [String: PetRosterEntry]

    init(entries: [PetRosterEntry]) {
        self.entries = entries
        self.byId = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private convenience init() {
        let loaded: [PetRosterEntry]
        if let url = Bundle.module.url(forResource: "roster", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([PetRosterEntry].self, from: data),
           !decoded.isEmpty {
            loaded = decoded
        } else {
            loaded = [PetRosterEntry(id: "fox", displayName: "Fox", category: .animal, icon: "🦊", attribution: "oga-wild-animals")]
        }
        self.init(entries: loaded)
    }

    public var ids: Set<String> { Set(entries.map(\.id)) }
    public func contains(_ id: String) -> Bool { byId[id] != nil }
    public func entry(_ id: String) -> PetRosterEntry? { byId[id] }
    public func displayName(for id: String) -> String { byId[id]?.displayName ?? id }
    public func icon(for id: String) -> String { byId[id]?.icon ?? "🐾" }

    public func grouped() -> [(category: PetRosterCategory, entries: [PetRosterEntry])] {
        PetRosterCategory.allCases.compactMap { cat in
            let items = entries.filter { $0.category == cat }
            return items.isEmpty ? nil : (cat, items)
        }
    }
}
