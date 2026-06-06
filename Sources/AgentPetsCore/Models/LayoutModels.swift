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

public enum PetSnap {
    public static let edgeInset: Double = 12
    public static let snapThreshold: Double = 64

    public static func snapToEdge(
        position: PetPosition,
        visibleFrame: VisibleFrame,
        petSize: PetSize,
        inset: Double = edgeInset,
        threshold: Double = snapThreshold
    ) -> PetPosition {
        var bestEdge: LineupEdge?
        var bestDistance = threshold + 1

        let rightDistance = (visibleFrame.x + visibleFrame.width) - (position.x + petSize.width)
        if rightDistance >= 0, rightDistance <= threshold, rightDistance < bestDistance {
            bestEdge = .right
            bestDistance = rightDistance
        }

        let leftDistance = position.x - visibleFrame.x
        if leftDistance >= 0, leftDistance <= threshold, leftDistance < bestDistance {
            bestEdge = .left
            bestDistance = leftDistance
        }

        let topDistance = (visibleFrame.y + visibleFrame.height) - (position.y + petSize.height)
        if topDistance >= 0, topDistance <= threshold, topDistance < bestDistance {
            bestEdge = .top
            bestDistance = topDistance
        }

        let bottomDistance = position.y - visibleFrame.y
        if bottomDistance >= 0, bottomDistance <= threshold, bottomDistance < bestDistance {
            bestEdge = .bottom
            bestDistance = bottomDistance
        }

        guard let edge = bestEdge else {
            return position
        }

        switch edge {
        case .right:
            return PetPosition(
                x: visibleFrame.x + visibleFrame.width - petSize.width - inset,
                y: position.y
            )
        case .left:
            return PetPosition(
                x: visibleFrame.x + inset,
                y: position.y
            )
        case .top:
            return PetPosition(
                x: position.x,
                y: visibleFrame.y + visibleFrame.height - petSize.height - inset
            )
        case .bottom:
            return PetPosition(
                x: position.x,
                y: visibleFrame.y + inset
            )
        }
    }
}
