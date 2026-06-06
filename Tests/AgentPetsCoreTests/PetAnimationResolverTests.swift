import XCTest
@testable import AgentPetsCore

final class PetAnimationResolverTests: XCTestCase {
    private let manifest = PetAnimationManifest(
        appearanceId: "agent-cat",
        displayName: "Agent Cat",
        frameWidth: 64,
        frameHeight: 48,
        scale: 3,
        defaultClip: AgentPetState.idle.rawValue,
        clips: [
            AgentPetState.idle.rawValue: PetAnimationClipDefinition(
                file: "idle.png",
                frames: 4,
                fps: 6,
                loop: true
            ),
            AgentPetState.coding.rawValue: PetAnimationClipDefinition(
                file: "paw.png",
                frames: 6,
                fps: 8,
                loop: true
            ),
            AgentPetState.waitingForUser.rawValue: PetAnimationClipDefinition(
                file: "alert.png",
                frames: 4,
                fps: 10,
                loop: true
            ),
        ]
    )

    func testResolvesDedicatedClipForKnownState() throws {
        let clip = try XCTUnwrap(PetAnimationResolver.clip(for: .coding, in: manifest))
        XCTAssertEqual(clip.file, "paw.png")
        XCTAssertEqual(clip.frames, 6)
        XCTAssertEqual(clip.fps, 8)
        XCTAssertEqual(clip.frameWidth, 64)
        XCTAssertEqual(clip.frameHeight, 48)
    }

    func testFallsBackToDefaultClipForMissingState() throws {
        let clip = try XCTUnwrap(PetAnimationResolver.clip(for: .blocked, in: manifest))
        XCTAssertEqual(clip.file, "idle.png")
        XCTAssertEqual(clip.frames, 4)
        XCTAssertEqual(clip.fps, 6)
    }

    func testResolvesWaitingForUserClip() throws {
        let clip = try XCTUnwrap(PetAnimationResolver.clip(for: .waitingForUser, in: manifest))
        XCTAssertEqual(clip.file, "alert.png")
        XCTAssertEqual(clip.frames, 4)
        XCTAssertEqual(clip.fps, 10)
    }

    func testReturnsNilWhenManifestHasNoResolvableClip() {
        let emptyManifest = PetAnimationManifest(
            appearanceId: "empty",
            displayName: "Empty",
            frameWidth: 32,
            frameHeight: 32,
            clips: [:]
        )
        XCTAssertNil(PetAnimationResolver.clip(for: .idle, in: emptyManifest))
    }
}
