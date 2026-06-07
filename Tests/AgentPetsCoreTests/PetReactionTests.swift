import XCTest
@testable import AgentPetsCore

final class PetReactionTests: XCTestCase {
    func testSameStateReturnsNone() {
        for state in AgentPetState.allCases {
            XCTAssertEqual(PetReaction.forTransition(from: state, to: state), .none)
        }
    }

    func testWaitingForUserTransitionUsesPulseAndNudge() {
        let reaction = PetReaction.forTransition(from: .coding, to: .waitingForUser)
        XCTAssertEqual(reaction, .combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0))
    }

    func testBlockedTransitionUsesPulseAndNudge() {
        let reaction = PetReaction.forTransition(from: .idle, to: .blocked)
        XCTAssertEqual(reaction, .combined(peakScale: 1.15, nudgeX: -6, nudgeY: 0))
    }

    func testErrorTransitionIsStrongerThanBlocked() {
        let blocked = PetReaction.forTransition(from: .coding, to: .blocked)
        let error = PetReaction.forTransition(from: .coding, to: .error)

        guard case .combined(let blockedScale, _, _) = blocked,
              case .combined(let errorScale, _, _) = error else {
            return XCTFail("Expected combined reactions")
        }

        XCTAssertGreaterThan(errorScale, blockedScale)
    }

    func testDoneTransitionCelebrates() {
        XCTAssertEqual(PetReaction.forTransition(from: .coding, to: .done), .celebrate)
    }

    func testIdleTransitionReturnsNone() {
        XCTAssertEqual(PetReaction.forTransition(from: .coding, to: .idle), .none)
    }

    func testCodingTransitionUsesDriftHint() {
        XCTAssertEqual(PetReaction.forTransition(from: .idle, to: .coding), .nudge(x: 3, y: 0))
    }

    func testResearchingTransitionUsesDriftHint() {
        XCTAssertEqual(PetReaction.forTransition(from: .idle, to: .researching), .nudge(x: 3, y: 0))
    }

    func testLongRunningTransitionUsesStretchPulse() {
        XCTAssertEqual(PetReaction.forTransition(from: .idle, to: .longRunning), .pulse(peakScale: 1.08))
    }

    func testNoneHasZeroDurationAndNoProgress() {
        XCTAssertEqual(PetReaction.none.duration, 0)
        XCTAssertNil(PetReaction.none.progress(elapsedSinceTrigger: 0))
    }

    func testDefaultReactionDurationIsPointSixSeconds() {
        XCTAssertEqual(PetReaction.combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0).duration, 0.6, accuracy: 0.001)
    }

    func testCelebrateDurationIsLonger() {
        XCTAssertEqual(PetReaction.celebrate.duration, 0.7, accuracy: 0.001)
    }

    func testProgressReturnsNilAfterDuration() {
        let reaction = PetReaction.combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0)
        XCTAssertNotNil(reaction.progress(elapsedSinceTrigger: 0.3))
        XCTAssertNil(reaction.progress(elapsedSinceTrigger: 0.6))
        XCTAssertNil(reaction.progress(elapsedSinceTrigger: 1.0))
    }

    func testPulsePeaksAtMidpoint() {
        let reaction = PetReaction.pulse(peakScale: 1.2)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0), 1.0, accuracy: 0.001)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0.5), 1.2, accuracy: 0.001)
        XCTAssertEqual(reaction.scaleMultiplier(at: 1.0), 1.0, accuracy: 0.001)
    }

    func testNudgePeaksAtMidpoint() {
        let reaction = PetReaction.nudge(x: 8, y: -4)
        XCTAssertEqual(reaction.offsetX(at: 0), 0, accuracy: 0.001)
        XCTAssertEqual(reaction.offsetX(at: 0.5), 8, accuracy: 0.001)
        XCTAssertEqual(reaction.offsetY(at: 0.5), -4, accuracy: 0.001)
        XCTAssertEqual(reaction.offsetX(at: 1.0), 0, accuracy: 0.001)
    }

    func testCelebrateHasBounceAndUpwardNudge() {
        let reaction = PetReaction.celebrate
        XCTAssertGreaterThan(reaction.scaleMultiplier(at: 0.35), 1.2)
        XCTAssertLessThan(reaction.scaleMultiplier(at: 0.55), 1.0)
        XCTAssertEqual(reaction.scaleMultiplier(at: 1.0), 1.0, accuracy: 0.001)
        XCTAssertLessThan(reaction.offsetY(at: 0.5), 0)
    }

    func testCombinedAppliesScaleAndOffsetTogether() {
        let reaction = PetReaction.combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0.5), 1.18, accuracy: 0.001)
        XCTAssertEqual(reaction.offsetX(at: 0.5), 8, accuracy: 0.001)
    }

    func testScaleMultiplierCanBeConstrainedForPanelHeadroom() {
        let reaction = PetReaction.celebrate

        XCTAssertGreaterThan(reaction.scaleMultiplier(at: 0.35), 1.2)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0.35, constrainedTo: 1.1), 1.1, accuracy: 0.001)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0.55, constrainedTo: 1.1), 0.95, accuracy: 0.001)
        XCTAssertEqual(reaction.scaleMultiplier(at: 0.35, constrainedTo: 0.8), 1.0, accuracy: 0.001)
    }
}
