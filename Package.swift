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
        .library(name: "RhoeMath", targets: ["RhoeMath"]),
        .library(name: "RhoeMathTeX", targets: ["RhoeMathTeX"]),
        .library(name: "RhoeMathMathML", targets: ["RhoeMathMathML"]),
        .library(name: "SwiftMathTeX", targets: ["RhoeMathTeX"]),
        .library(name: "SwiftMathMathML", targets: ["RhoeMathMathML"]),
        .library(name: "SwiftMathStructural", targets: ["SwiftMathStructural"])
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
        .target(name: "RhoeMathTeX", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]),
        .target(name: "RhoeMathMathML", dependencies: ["RhoeMathModel", "RhoeMathCatalog"]),
        .target(name: "SwiftMathStructural", dependencies: ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathMathML"]),
        .testTarget(name: "RhoeMathMathMLTests", dependencies: ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", "RhoeMathMathML", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathTeXTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathNotationTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]),
        .testTarget(name: "RhoeMathFoundationContractTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathContractTests"),
        .testTarget(name: "RhoeMathFoundationOpenTypeContractTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathOpenTypeSharedTests"),
        .testTarget(name: "SM02StructuralTests", dependencies: ["SwiftMathStructural", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathMathML"]),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "RhoeMathModel", "RhoeMathNotation", "RhoeMathCatalog"])
    ],
    swiftLanguageModes: [.v6]
)
