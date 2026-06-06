import XCTest
@testable import AgentPetsCore

final class PetAnimationClockTests: XCTestCase {
    func testSingleFrameAlwaysReturnsZero() {
        let clip = PetAnimationClip(
            file: "idle.png",
            frames: 1,
            fps: 8,
            loop: true,
            frameWidth: 64,
            frameHeight: 64
        )

        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0, clip: clip), 0)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0.5, clip: clip), 0)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 10, clip: clip), 0)
    }

    func testLoopingClipWrapsUsingFPS() {
        let clip = PetAnimationClip(
            file: "walk.png",
            frames: 4,
            fps: 2,
            loop: true,
            frameWidth: 64,
            frameHeight: 64
        )

        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0, clip: clip), 0)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0.25, clip: clip), 0)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0.5, clip: clip), 1)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 1.0, clip: clip), 2)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 2.0, clip: clip), 0)
    }

    func testNonLoopingClipClampsToLastFrame() {
        let clip = PetAnimationClip(
            file: "jump.png",
            frames: 4,
            fps: 2,
            loop: false,
            frameWidth: 64,
            frameHeight: 64
        )

        XCTAssertEqual(PetAnimationClock.frameIndex(at: 0, clip: clip), 0)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 1.5, clip: clip), 3)
        XCTAssertEqual(PetAnimationClock.frameIndex(at: 10, clip: clip), 3)
    }

    func testNormalizesInvalidClipTiming() {
        let clip = PetAnimationClip(
            file: "idle.png",
            frames: 0,
            fps: 0,
            loop: true,
            frameWidth: 64,
            frameHeight: 64
        )

        XCTAssertEqual(PetAnimationClock.frameIndex(at: 1.5, clip: clip), 0)
    }
}
