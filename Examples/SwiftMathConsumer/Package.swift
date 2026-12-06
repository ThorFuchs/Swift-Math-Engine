// swift-tools-version: 6.4
import PackageDescription
let package = Package(
    name: "SwiftMathConsumer",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../..")],
    targets: [.executableTarget(name: "SwiftMathConsumer", dependencies: [
        .product(name: "SwiftMathEngine", package: "Swift-Math-Engine")
    ])]
)
