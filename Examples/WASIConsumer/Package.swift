// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "WASIConsumer", platforms: [.macOS("27.0")], dependencies: [.package(path: "../..")], targets: [
    .executableTarget(name: "WASIConsumer", dependencies: [
        .product(name: "SwiftMathEngine", package: "Swift-Math-Engine"),
        .product(name: "SwiftMathBootstrap", package: "Swift-Math-Engine"),
        .product(name: "RhoeMathModel", package: "Swift-Math-Engine"),
        .product(name: "RhoeMathCatalog", package: "Swift-Math-Engine"),
        .product(name: "RhoeMathTeX", package: "Swift-Math-Engine")
    ], resources: [.process("Resources")])
])
