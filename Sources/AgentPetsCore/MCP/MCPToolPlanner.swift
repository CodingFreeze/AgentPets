import Foundation

public enum MCPPlan: Equatable, Sendable {
    case updateState(petId: String, state: AgentPetState, message: String?)
    case updateAppearance(petId: String, appearanceId: String)
}

public enum MCPToolError: Error, Equatable {
    case noPet
    case badArguments(String)
    case unknownTool(String)
}

public enum MCPToolPlanner {
    public static func plan(tool: String, arguments: [String: String], petId: String?) throws -> MCPPlan {
        guard let petId else { throw MCPToolError.noPet }
        switch tool {
        case "set_status":
            guard let raw = arguments["state"] else { throw MCPToolError.badArguments("state") }
            guard let state = AgentPetState(rawValue: raw) else { throw MCPToolError.badArguments("state=\(raw)") }
            return .updateState(petId: petId, state: state, message: arguments["message"])
        case "set_pet":
            guard let appearance = arguments["appearance"] else { throw MCPToolError.badArguments("appearance") }
            return .updateAppearance(petId: petId, appearanceId: PetAppearance.resolved(for: appearance))
        default:
            throw MCPToolError.unknownTool(tool)
        }
    }
}
