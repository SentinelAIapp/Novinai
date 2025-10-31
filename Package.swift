// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NovinAdaptiveSDK",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "NovinIntelligence",
            targets: ["NovinIntelligence"]
        ),
        .library(
            name: "GuardianTeaser",
            targets: ["GuardianTeaser"]
        ),
        .executable(
            name: "FreshScenarios",
            targets: ["FreshScenarios"]
        ),
        .executable(
            name: "ThoughtProcessAnalysis",
            targets: ["ThoughtProcessAnalysis"]
        ),
        .executable(
            name: "QuantumConsciousnessEngine",
            targets: ["QuantumConsciousnessEngine"]
        ),
        .executable(
            name: "QuantumRealityForge",
            targets: ["QuantumRealityForge"]
        ),
        .executable(
            name: "QuantumIntelligenceDemonstration",
            targets: ["QuantumIntelligenceDemonstration"]
        ),
        .executable(
            name: "MarketSuperiorityTest",
            targets: ["MarketSuperiorityTest"]
        ),
        .executable(
            name: "TestRunner",
            targets: ["TestRunner"]
        ),
        .executable(
            name: "TestSummaryOutput",
            targets: ["TestSummaryOutput"]
        ),
        .executable(
            name: "TraceTest3",
            targets: ["TraceTest3"]
        ),
        .executable(
            name: "QuickTest3",
            targets: ["QuickTest3"]
        ),
        .executable(
            name: "DirectTest",
            targets: ["DirectTest"]
        ),
        .executable(
            name: "CLITestRunner",
            targets: ["CLITestRunner"]
        )
    ],
    targets: [
        .target(
            name: "NovinIntelligence",
            path: "NovinIntelligence",
            exclude: [
                "Documentation/ESSENTIAL_GUIDE.md",
                "GuardianTeaser.swift",
                "Tests",
                "Learning/ParallelReasoningAgentTrainer.swift"
            ],
            resources: [
                .copy("Rules/rules.json")
            ]
        ),
        .target(
            name: "GuardianTeaser",
            path: "NovinIntelligence",
            sources: [
                "GuardianTeaser.swift"
            ]
        ),
        .executableTarget(
            name: "FreshScenarios",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["FreshScenarios.swift"]
        ),
        .executableTarget(
            name: "ThoughtProcessAnalysis",
            dependencies: [],
            path: ".",
            sources: ["ThoughtProcessAnalysis.swift"]
        ),
        .executableTarget(
            name: "QuantumConsciousnessEngine",
            dependencies: [],
            path: ".",
            sources: ["QuantumConsciousnessEngine.swift"]
        ),
        .executableTarget(
            name: "QuantumRealityForge",
            dependencies: [],
            path: ".",
            sources: ["QuantumRealityForge.swift"]
        ),
        .executableTarget(
            name: "QuantumIntelligenceDemonstration",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["QuantumIntelligenceDemonstration.swift"]
        ),
        .executableTarget(
            name: "MarketSuperiorityTest",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["MarketSuperiorityTest.swift"]
        ),
        .executableTarget(
            name: "TestRunner",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["TestRunner.swift"]
        ),
        .executableTarget(
            name: "TestSummaryOutput",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["TestSummaryOutput.swift"]
        ),
        .executableTarget(
            name: "TraceTest3",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["TraceTest3.swift"]
        ),
        .executableTarget(
            name: "QuickTest3",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["QuickTest3.swift"]
        ),
        .executableTarget(
            name: "DirectTest",
            dependencies: ["NovinIntelligence"],
            path: ".",
            sources: ["DirectTest.swift"]
        ),
        .executableTarget(
            name: "CLITestRunner",
            dependencies: ["NovinIntelligence"],
            path: "Tests/CLITestRunner"
        ),
        .testTarget(
            name: "NovinIntelligenceTests",
            dependencies: ["NovinIntelligence"],
            path: "NovinIntelligence/Tests"
        )
    ]
)
