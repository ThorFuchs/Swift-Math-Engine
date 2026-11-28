// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "SwiftMathEngine",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "SwiftMathBootstrap", targets: ["SwiftMathBootstrap"]),
        .library(name: "RhoeMathModel", targets: ["RhoeMathModel"]),
        .library(name: "RhoeMathNotation", targets: ["RhoeMathNotation"]),
        .library(name: "RhoeMathCatalog", targets: ["RhoeMathCatalog"]),
        .library(name: "RhoeMath", targets: ["RhoeMath"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git",
                 exact: "5.2.0")
    ],
    targets: [
        .target(name: "SwiftMathDigest", dependencies: [
            .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))
        ]),
        .target(name: "SwiftMathBootstrap", dependencies: ["SwiftMathDigest"]),
        .testTarget(name: "SwiftMathDigestTests", dependencies: ["SwiftMathDigest"]),
        .testTarget(name: "SwiftMathBootstrapTests", dependencies: ["SwiftMathBootstrap"]),
        .target(name: "RhoeMathModel", resources: [.process("Resources")]),
        .target(name: "RhoeMathNotation", dependencies: ["RhoeMathModel"]),
        .target(name: "RhoeMathCatalog", dependencies: ["RhoeMathModel", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "RhoeMath", dependencies: ["RhoeMathModel"]),
        .testTarget(name: "RhoeMathNotationTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]),
        .testTarget(name: "RhoeMathFoundationContractTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathContractTests"),
        .testTarget(name: "RhoeMathFoundationOpenTypeContractTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathOpenTypeSharedTests"),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "RhoeMathModel", "RhoeMathNotation", "RhoeMathCatalog"])
    ],
    swiftLanguageModes: [.v6]
)
