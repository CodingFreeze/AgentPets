import Foundation

public enum LineupEdge: String, Codable, Sendable {
    case right
    case left
    case top
    case bottom
}

public struct LineupRequest: Codable, Equatable, Sendable {
    public var edge: LineupEdge
    public var spacing: Double

    public init(edge: LineupEdge = .right, spacing: Double = 12) {
        self.edge = edge
        self.spacing = spacing
    }
}

public struct VisibleFrame: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct PetSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public enum PetLineup {
    public static func calculate(
        sessions: [PetSession],
        request: LineupRequest,
        visibleFrame: VisibleFrame,
        petSize: PetSize
    ) -> [String: PetPosition] {
        var result: [String: PetPosition] = [:]

        for (index, session) in sessions.enumerated() {
            let verticalOffset = Double(index) * (petSize.height + request.spacing)
            let horizontalOffset = Double(index) * (petSize.width + request.spacing)

            switch request.edge {
            case .right:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + visibleFrame.width - petSize.width - request.spacing,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing - verticalOffset
                )
            case .left:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing - verticalOffset
                )
            case .top:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing + horizontalOffset,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing
                )
            case .bottom:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing + horizontalOffset,
                    y: visibleFrame.y + request.spacing
                )
            }
        }

        return result
    }
}
