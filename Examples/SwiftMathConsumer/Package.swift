// swift-tools-version: 6.4
import PackageDescription
var consumerDependencies: [Target.Dependency] = [.product(name: "SwiftMathEngine", package: "Swift-Math-Engine")]
#if os(macOS)
consumerDependencies.append(.product(name: "SwiftMathUI", package: "Swift-Math-Engine"))
#endif
let package = Package(
    name: "SwiftMathConsumer",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../..")],
    targets: [
        .executableTarget(name: "SwiftMathConsumer", dependencies: consumerDependencies),
        .executableTarget(name: "SwiftMathMacroConsumer", dependencies: [
            .product(name: "SwiftMathEngine", package: "Swift-Math-Engine")
        ])
    ]
)
