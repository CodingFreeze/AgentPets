import XCTest
@testable import AgentPetsCore

final class PetAnimationManifestTests: XCTestCase {
    private let sampleJSON = """
    {
      "appearanceId": "agent-cat",
      "displayName": "Agent Cat",
      "frameWidth": 64,
      "frameHeight": 48,
      "scale": 3,
      "defaultClip": "idle",
      "clips": {
        "idle": { "file": "idle.png", "frames": 4, "fps": 6, "loop": true },
        "coding": { "file": "paw.png", "frames": 6, "fps": 8, "loop": true }
      }
    }
    """

    func testDecodesClipWithAllFields() throws {
        let manifest = try decodeManifest(sampleJSON)

        let clip = try XCTUnwrap(manifest.clip(for: .idle))
        XCTAssertEqual(clip.file, "idle.png")
        XCTAssertEqual(clip.frames, 4)
        XCTAssertEqual(clip.fps, 6)
        XCTAssertTrue(clip.loop)
        XCTAssertEqual(clip.frameWidth, 64)
        XCTAssertEqual(clip.frameHeight, 48)
    }

    func testMissingStateFallsBackToDefaultIdleClip() throws {
        let manifest = try decodeManifest(sampleJSON)

        let clip = try XCTUnwrap(manifest.clip(for: .blocked))
        XCTAssertEqual(clip.file, "idle.png")
        XCTAssertEqual(clip.frames, 4)
        XCTAssertEqual(clip.fps, 6)
        XCTAssertTrue(clip.loop)
        XCTAssertEqual(clip.frameWidth, 64)
        XCTAssertEqual(clip.frameHeight, 48)
    }

    func testClipDefaultsLoopToTrueWhenOmitted() throws {
        let json = """
        {
          "appearanceId": "agent-cat",
          "displayName": "Agent Cat",
          "frameWidth": 32,
          "frameHeight": 32,
          "clips": {
            "idle": { "file": "idle.png", "frames": 1, "fps": 1 }
          }
        }
        """

        let manifest = try decodeManifest(json)
        let clip = try XCTUnwrap(manifest.clip(for: .idle))
        XCTAssertTrue(clip.loop)
    }

    func testNormalizesInvalidFramesAndFPS() throws {
        let json = """
        {
          "appearanceId": "agent-cat",
          "displayName": "Agent Cat",
          "frameWidth": 32,
          "frameHeight": 32,
          "clips": {
            "idle": { "file": "idle.png", "frames": 0, "fps": 0, "loop": false }
          }
        }
        """

        let manifest = try decodeManifest(json)
        let clip = try XCTUnwrap(manifest.clip(for: .idle))
        XCTAssertEqual(clip.frames, 1)
        XCTAssertEqual(clip.fps, 1)
        XCTAssertFalse(clip.loop)
    }

    private func decodeManifest(_ json: String) throws -> PetAnimationManifest {
        let data = try XCTUnwrap(json.data(using: .utf8))
        return try JSONDecoder().decode(PetAnimationManifest.self, from: data)
    }
}
