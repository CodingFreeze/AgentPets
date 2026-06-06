import Foundation

public struct PetMotionProfile: Equatable, Sendable {
    public static let driftLimit: Double = 4
    private static let attentionAmplitudeMultiplier: Double = 1.35
    private static let attentionPeriodMultiplier: Double = 0.85

    public var bobAmplitude: Double
    public var bobPeriod: Double
    public var driftX: Double
    public var glowOpacity: Double

    public init(
        bobAmplitude: Double,
        bobPeriod: Double,
        driftX: Double = 0,
        glowOpacity: Double = 0
    ) {
        self.bobAmplitude = bobAmplitude
        self.bobPeriod = max(bobPeriod, 0.1)
        self.driftX = driftX
        self.glowOpacity = min(max(glowOpacity, 0), 1)
    }

    public static func profile(for state: AgentPetState) -> PetMotionProfile {
        switch state {
        case .idle:
            return PetMotionProfile(bobAmplitude: 2, bobPeriod: 3.0, glowOpacity: 0.15)
        case .coding:
            return PetMotionProfile(bobAmplitude: 3, bobPeriod: 2.2, glowOpacity: 0.35)
        case .researching:
            return PetMotionProfile(bobAmplitude: 2.5, bobPeriod: 2.8, driftX: 0.3, glowOpacity: 0.3)
        case .waitingForUser:
            return PetMotionProfile(bobAmplitude: 5, bobPeriod: 1.4, glowOpacity: 0.7)
        case .done:
            return PetMotionProfile(bobAmplitude: 4, bobPeriod: 1.8, glowOpacity: 0.5)
        case .blocked:
            return PetMotionProfile(bobAmplitude: 4.5, bobPeriod: 1.6, glowOpacity: 0.65)
        case .error:
            return PetMotionProfile(bobAmplitude: 5, bobPeriod: 1.2, glowOpacity: 0.75)
        case .longRunning:
            return PetMotionProfile(bobAmplitude: 2, bobPeriod: 4.5, glowOpacity: 0.25)
        }
    }

    public func effectiveBobAmplitude(for state: AgentPetState) -> Double {
        guard state.isAttentionState else {
            return bobAmplitude
        }
        return bobAmplitude * Self.attentionAmplitudeMultiplier
    }

    public func effectiveBobPeriod(for state: AgentPetState) -> Double {
        guard state.isAttentionState else {
            return bobPeriod
        }
        return bobPeriod * Self.attentionPeriodMultiplier
    }

    public func bobOffsetY(at elapsed: TimeInterval, for state: AgentPetState) -> Double {
        let amplitude = effectiveBobAmplitude(for: state)
        let period = effectiveBobPeriod(for: state)
        let phase = (2 * Double.pi * elapsed) / period
        return sin(phase) * amplitude
    }

    public func driftOffsetX(at elapsed: TimeInterval) -> Double {
        guard driftX != 0 else {
            return 0
        }

        let rawOffset = driftX * elapsed
        let wrapped = rawOffset.truncatingRemainder(dividingBy: Self.driftLimit * 2)
        let centered = wrapped - Self.driftLimit
        return min(max(centered, -Self.driftLimit), Self.driftLimit)
    }
}
