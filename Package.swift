// swift-tools-version: 6.2
import PackageDescription


let package = Package(
    name: "ProductFinder",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ProductFinder", targets: ["ProductFinder"]),
        .executable(name: "pf", targets: ["pf"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.0"),
    ],
    targets: [
        .target(
            name: "ProductFinderCore",
            dependencies: ["SwiftSoup"],
            // FoundationModels exists only on macOS 26+: link it weakly so the app still runs on 14/15.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"])]
        ),
        .executableTarget(
            name: "ProductFinder",
            dependencies: ["ProductFinderCore"]
        ),
        .executableTarget(
            name: "pf",
            dependencies: ["ProductFinderCore"]
        ),
        // Tests run as a plain executable: `swift run pf-tests` (no Xcode needed).
        .executableTarget(
            name: "pf-tests",
            dependencies: ["ProductFinderCore", "SwiftSoup"],
            path: "Tests/pf-tests",
            exclude: ["Fixtures"],
            swiftSettings: [.unsafeFlags(["-enable-testing"])]
        ),
    ]
)
