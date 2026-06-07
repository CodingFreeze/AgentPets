// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgentPets",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AgentPets", targets: ["AgentPets"]),
        .executable(name: "agent-pets", targets: ["AgentPetsCLI"]),
        .executable(name: "agent-pets-mcp", targets: ["AgentPetsMCP"])
    ],
    targets: [
        .target(
            name: "AgentPetsCore",
            path: "Sources/AgentPetsCore",
            resources: [ .copy("Resources/roster.json") ]
        ),
        .executableTarget(
            name: "AgentPets",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPets",
            exclude: [
                "Resources/Pets/LICENSES.md",
                "Resources/Pets/downloads",
                "Resources/Sounds/LICENSES.md",
                "Resources/Sounds/spawn.aiff",
                "Resources/Sounds/blocked.aiff",
                "Resources/Sounds/downloads"
            ],
            resources: [
                .copy("Resources/Pets/fox"),
                .copy("Resources/Pets/wolf"),
                .copy("Resources/Pets/bear"),
                .copy("Resources/Pets/deer"),
                .copy("Resources/Pets/rabbit"),
                .copy("Resources/Pets/boar"),
                .copy("Resources/Pets/parrot"),
                .copy("Resources/Pets/slime"),
                .copy("Resources/Pets/mushroom"),
                .copy("Resources/Pets/eye"),
                .copy("Resources/Pets/ghost"),
                .copy("Resources/Pets/robot"),
                .copy("Resources/Sounds/sounds.json"),
                .copy("Resources/Sounds/attention.aiff"),
                .copy("Resources/Sounds/done.aiff"),
                .copy("Resources/Sounds/error.aiff")
            ]
        ),
        .executableTarget(
            name: "AgentPetsCLI",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPetsCLI"
        ),
        .executableTarget(
            name: "AgentPetsMCP",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPetsMCP"
        ),
        .testTarget(
            name: "AgentPetsCoreTests",
            dependencies: ["AgentPetsCore"],
            path: "Tests/AgentPetsCoreTests"
        )
    ]
)
