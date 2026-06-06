import XCTest
@testable import AgentPetsCore

final class MCPPetIdResolverTests: XCTestCase {
    func testExplicitEnvWins() {
        let id = MCPPetIdResolver.resolve(env: ["AGENTPETS_PET_ID": "explicit"], currentDirectoryPath: "/proj", registryLookup: { _ in "from-registry" })
        XCTAssertEqual(id, "explicit")
    }
    func testFallsBackToRegistryByCurrentDir() {
        let id = MCPPetIdResolver.resolve(env: [:], currentDirectoryPath: "/proj", registryLookup: { $0 == "/proj" ? "pet-proj" : nil })
        XCTAssertEqual(id, "pet-proj")
    }
    func testPetCwdEnvOverridesCurrentDir() {
        let id = MCPPetIdResolver.resolve(env: ["AGENTPETS_PET_CWD": "/other"], currentDirectoryPath: "/proj", registryLookup: { $0 == "/other" ? "pet-other" : nil })
        XCTAssertEqual(id, "pet-other")
    }
    func testNilWhenNothingResolves() {
        let id = MCPPetIdResolver.resolve(env: [:], currentDirectoryPath: "/proj", registryLookup: { _ in nil })
        XCTAssertNil(id)
    }
    func testEmptyExplicitEnvIgnored() {
        let id = MCPPetIdResolver.resolve(env: ["AGENTPETS_PET_ID": ""], currentDirectoryPath: "/proj", registryLookup: { _ in "reg" })
        XCTAssertEqual(id, "reg")
    }
}
