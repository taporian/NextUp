// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NextUpKit",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "NextUpKit", targets: ["NextUpKit"])
    ],
    targets: [
        .target(name: "NextUpKit"),
        .testTarget(name: "NextUpKitTests", dependencies: ["NextUpKit"], resources: [.copy("Fixtures")])
    ]
)
