// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TandyCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "TandyCore", targets: ["TandyCore"])],
    dependencies: [.package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")],
    targets: [
        .target(name: "TandyCore", dependencies: ["ZIPFoundation"], path: "Sources/Core"),
        .testTarget(name: "TandyCoreTests", dependencies: ["TandyCore", "ZIPFoundation"], path: "Tests/TandyCoreTests")
    ]
)
