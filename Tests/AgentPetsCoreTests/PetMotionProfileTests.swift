import XCTest
@testable import AgentPetsCore

final class PetMotionProfileTests: XCTestCase {
    func testEachStateHasDistinctBaseProfile() {
        let profiles = AgentPetState.allCases.map { PetMotionProfile.profile(for: $0) }
        let signatures = Set(profiles.map { "\($0.bobAmplitude)-\($0.bobPeriod)-\($0.driftX)" })
        XCTAssertGreaterThan(signatures.count, 1)
    }

    func testIdleProfileIsCalm() {
        let profile = PetMotionProfile.profile(for: .idle)
        XCTAssertEqual(profile.bobAmplitude, 2, accuracy: 0.001)
        XCTAssertEqual(profile.bobPeriod, 3.0, accuracy: 0.001)
        XCTAssertEqual(profile.driftX, 0, accuracy: 0.001)
    }

    func testCodingProfileIsBusierThanIdle() {
        let idle = PetMotionProfile.profile(for: .idle)
        let coding = PetMotionProfile.profile(for: .coding)
        XCTAssertGreaterThan(coding.bobAmplitude, idle.bobAmplitude)
        XCTAssertLessThan(coding.bobPeriod, idle.bobPeriod)
    }

    func testResearchingProfileHasHorizontalDrift() {
        let profile = PetMotionProfile.profile(for: .researching)
        XCTAssertGreaterThan(profile.driftX, 0)
    }

    func testAttentionStatesHaveHigherAmplitudeThanIdle() {
        let idle = PetMotionProfile.profile(for: .idle)
        for state in [AgentPetState.waitingForUser, .blocked, .error] {
            let profile = PetMotionProfile.profile(for: state)
            XCTAssertGreaterThan(
                profile.effectiveBobAmplitude(for: state),
                idle.effectiveBobAmplitude(for: .idle),
                "\(state) should bob more than idle"
            )
        }
    }

    func testAttentionStatesHaveFasterEffectivePeriodThanBase() {
        let waiting = PetMotionProfile.profile(for: .waitingForUser)
        XCTAssertLessThan(
            waiting.effectiveBobPeriod(for: .waitingForUser),
            waiting.bobPeriod
        )
    }

    func testNonAttentionStatesUseBaseAmplitudeAndPeriod() {
        let coding = PetMotionProfile.profile(for: .coding)
        XCTAssertEqual(coding.effectiveBobAmplitude(for: .coding), coding.bobAmplitude, accuracy: 0.001)
        XCTAssertEqual(coding.effectiveBobPeriod(for: .coding), coding.bobPeriod, accuracy: 0.001)
    }

    func testBobOffsetUsesSineWave() {
        let profile = PetMotionProfile.profile(for: .idle)
        let atStart = profile.bobOffsetY(at: 0, for: .idle)
        let atQuarter = profile.bobOffsetY(at: profile.bobPeriod / 4, for: .idle)
        XCTAssertEqual(atStart, 0, accuracy: 0.001)
        XCTAssertGreaterThan(atQuarter, 0)
    }

    func testDriftOffsetWrapsWithinBounds() {
        let profile = PetMotionProfile.profile(for: .researching)
        let farFuture = profile.driftOffsetX(at: 100)
        XCTAssertLessThanOrEqual(abs(farFuture), PetMotionProfile.driftLimit)
    }

    func testGlowOpacityRangesFromZeroToOne() {
        for state in AgentPetState.allCases {
            let profile = PetMotionProfile.profile(for: state)
            XCTAssertGreaterThanOrEqual(profile.glowOpacity, 0)
            XCTAssertLessThanOrEqual(profile.glowOpacity, 1)
        }
    }
}
