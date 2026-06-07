import Foundation

public enum PetReaction: Equatable, Sendable {
    case none
    case pulse(peakScale: Double)
    case nudge(x: Double, y: Double)
    case celebrate
    case combined(peakScale: Double, nudgeX: Double, nudgeY: Double)

    public static let defaultDuration: TimeInterval = 0.6

    public var duration: TimeInterval {
        switch self {
        case .none:
            return 0
        case .pulse:
            return 0.5
        case .nudge:
            return 0.4
        case .celebrate:
            return 0.7
        case .combined:
            return Self.defaultDuration
        }
    }

    public static func forTransition(from oldState: AgentPetState, to newState: AgentPetState) -> PetReaction {
        guard oldState != newState else {
            return .none
        }

        switch newState {
        case .waitingForUser:
            return .combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0)
        case .blocked:
            return .combined(peakScale: 1.15, nudgeX: -6, nudgeY: 0)
        case .error:
            return .combined(peakScale: 1.20, nudgeX: 4, nudgeY: 0)
        case .done:
            return .celebrate
        case .coding, .researching:
            return .nudge(x: 3, y: 0)
        case .longRunning:
            // Enter transition only; periodic stretch while persisting is follow-up (45–60s timer).
            return .pulse(peakScale: 1.08)
        case .idle:
            return .none
        }
    }

    public func progress(elapsedSinceTrigger: TimeInterval) -> Double? {
        guard self != .none else {
            return nil
        }

        let total = duration
        guard elapsedSinceTrigger >= 0, elapsedSinceTrigger < total else {
            return nil
        }

        return elapsedSinceTrigger / total
    }

    public func scaleMultiplier(at progress: Double) -> Double {
        let clamped = min(max(progress, 0), 1)

        switch self {
        case .none:
            return 1.0
        case .pulse(let peakScale):
            return 1.0 + (peakScale - 1.0) * Self.envelope(clamped)
        case .nudge:
            return 1.0
        case .celebrate:
            return Self.celebrateScale(at: clamped)
        case .combined(let peakScale, _, _):
            return 1.0 + (peakScale - 1.0) * Self.envelope(clamped)
        }
    }

    public func scaleMultiplier(at progress: Double, constrainedTo maxMultiplier: Double?) -> Double {
        let rawMultiplier = scaleMultiplier(at: progress)
        guard let maxMultiplier else {
            return rawMultiplier
        }

        return min(rawMultiplier, max(1.0, maxMultiplier))
    }

    public func offsetX(at progress: Double) -> Double {
        let clamped = min(max(progress, 0), 1)

        switch self {
        case .none, .pulse, .celebrate:
            return 0
        case .nudge(let x, _):
            return x * Self.envelope(clamped)
        case .combined(_, let nudgeX, _):
            return nudgeX * Self.envelope(clamped)
        }
    }

    public func offsetY(at progress: Double) -> Double {
        let clamped = min(max(progress, 0), 1)

        switch self {
        case .none, .pulse:
            return 0
        case .nudge(_, let y):
            return y * Self.envelope(clamped)
        case .celebrate:
            return -10 * Self.envelope(clamped)
        case .combined(_, _, let nudgeY):
            return nudgeY * Self.envelope(clamped)
        }
    }

    private static func envelope(_ progress: Double) -> Double {
        sin(progress * .pi)
    }

    private static func celebrateScale(at progress: Double) -> Double {
        let keyframes: [(Double, Double)] = [
            (0.0, 1.0),
            (0.35, 1.25),
            (0.55, 0.95),
            (1.0, 1.0),
        ]

        for index in 0..<(keyframes.count - 1) {
            let start = keyframes[index]
            let end = keyframes[index + 1]
            if progress >= start.0, progress <= end.0 {
                let span = end.0 - start.0
                guard span > 0 else {
                    return end.1
                }
                let t = (progress - start.0) / span
                return start.1 + (end.1 - start.1) * t
            }
        }

        return 1.0
    }
}
