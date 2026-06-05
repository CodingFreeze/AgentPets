// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgentPets",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AgentPets", targets: ["AgentPets"]),
        .executable(name: "agent-pets", targets: ["AgentPetsCLI"])
    ],
    targets: [
        .target(
            name: "AgentPetsCore",
            path: "Sources/AgentPetsCore"
        ),
        .executableTarget(
            name: "AgentPets",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPets",
            exclude: [
                "Resources/Pets/downloads",
                "Resources/Sounds/downloads"
            ],
            resources: [
                .copy("Resources/Pets"),
                .copy("Resources/Sounds")
            ]
        ),
        .executableTarget(
            name: "AgentPetsCLI",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPetsCLI"
        ),
        .testTarget(
            name: "AgentPetsCoreTests",
            dependencies: ["AgentPetsCore"],
            path: "Tests/AgentPetsCoreTests"
        )
    ]
)
