// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OnDeviceAI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "OnDeviceAI",
            targets: ["OnDeviceAI"]
        ),
        .library(
            name: "FoundationModelsKit",
            targets: ["FoundationModelsKit"]
        ),
        .library(
            name: "OnDeviceAIExamples",
            targets: ["OnDeviceAIExamples"]
        )
    ],
    dependencies: [
        // Внешние зависимости если нужны
    ],
    targets: [
        .target(
            name: "OnDeviceAI",
            dependencies: [],
            path: "Sources/OnDeviceAI",
            resources: [
                .process("Resources")
            ]
        ),
        .target(
            name: "FoundationModelsKit",
            dependencies: [],
            path: "Sources/FoundationModels"
        ),
        .target(
            name: "OnDeviceAIExamples",
            dependencies: ["OnDeviceAI", "FoundationModelsKit"],
            path: "Sources/Examples"
        ),
        .testTarget(
            name: "OnDeviceAITests",
            dependencies: ["OnDeviceAI"]
        )
    ]
)
