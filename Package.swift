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
        .library(name: "SwiftMathStructural", targets: ["SwiftMathStructural"]),
        .library(name: "RhoeMathLayout", targets: ["RhoeMathLayout"]),
        .library(name: "RhoeMathFixtureKit", targets: ["RhoeMathFixtureKit"]),
        .library(name: "RhoeMathFontData", targets: ["RhoeMathFontData"]),
        .library(name: "RhoeMathKaTeXResources", targets: ["RhoeMathKaTeXResources"]),
        .library(name: "RhoeMathOpenTypeResources", targets: ["RhoeMathOpenTypeResources"])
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
        .target(name: "RhoeMathFontData", dependencies: ["RhoeMathModel", "SwiftMathDigest"]),
        .target(name: "RhoeMathKaTeXResources", resources: [.copy("Resources")]),
        .target(name: "RhoeMathOpenTypeResources", dependencies: ["RhoeMathModel", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "RhoeMathLayout", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathNotation"]),
        .target(name: "RhoeMathFixtureKit", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", "RhoeMathLayout", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "RhoeMathContractFixtures", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathFixtureKit", "SwiftMathDigest"]),
        .testTarget(name: "RhoeMathFixtureKitTests", dependencies: ["RhoeMathFixtureKit", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathNotation", "RhoeMathMathML"]),
        .testTarget(name: "RhoeMathLayoutTests", dependencies: ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathNotation", "RhoeMathFontData", "RhoeMathOpenTypeResources", "RhoeMathLayout", "RhoeMathFixtureKit", "RhoeMathContractFixtures"]),
        .testTarget(name: "SM0232Tests", dependencies: ["RhoeMathContractFixtures", "RhoeMathFixtureKit", "RhoeMathModel", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathFontDataTests", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathKaTeXResources", "RhoeMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathMathMLTests", dependencies: ["RhoeMathFixtureKit", "RhoeMathContractFixtures", "RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", "RhoeMathMathML", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathTeXTests", dependencies: ["RhoeMathContractFixtures", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathNotationTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]),
        .testTarget(name: "RhoeMathFoundationContractTests", dependencies: ["RhoeMath", "RhoeMathContractFixtures", "RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathContractTests"),
        .testTarget(name: "RhoeMathFoundationOpenTypeContractTests", dependencies: ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathFontData", "RhoeMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))], path: "Tests/RhoeMathOpenTypeSharedTests"),
        .testTarget(name: "SM02StructuralTests", dependencies: ["SwiftMathStructural", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathMathML"]),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "RhoeMathModel", "RhoeMathNotation", "RhoeMathCatalog"])
    ],
    swiftLanguageModes: [.v6]
)

#if os(macOS)
package.targets.append(.testTarget(name: "RhoeMathPinnedEvidenceTests", dependencies: ["RhoeMathContractFixtures"]))
#endif
