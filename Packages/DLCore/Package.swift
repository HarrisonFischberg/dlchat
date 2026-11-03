// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DLCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DLCore", targets: ["DLCore"])],
    targets: [
        .target(
            name: "DLCore",
            resources: [.copy("Resources/words.txt"), .copy("Resources/dictionary.txt")],
            swiftSettings: [.unsafeFlags(["-warnings-as-errors"])]
        ),
        .testTarget(name: "DLCoreTests", dependencies: ["DLCore"], exclude: ["vectors.json"]),
    ]
)
