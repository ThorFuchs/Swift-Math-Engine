// swift-tools-version: 6.4
import PackageDescription

var layoutTestDependencies: [Target.Dependency] = ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathNotation", "SwiftMathFontData", "SwiftMathOpenTypeResources", "SwiftMathLayout", "SwiftMathFixtureKit", "SwiftMathContractFixtures"]
var sharedTestDependencies: [Target.Dependency] = ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathFontData", "SwiftMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]
#if os(macOS)
layoutTestDependencies += ["SwiftMathAppleFonts", "SwiftMathNativeContracts"]
sharedTestDependencies += ["SwiftMathAppleFonts"]
let nativeLayoutExcludes: [String] = []
#else
let nativeLayoutExcludes: [String] = [
    "AuthoringDistanceUnderflowRegressionTests.swift",
    "AuthoringSourceLayoutTests.swift",
    "AuthoringStretchLayoutTests.swift",
    "AuthoringTestSupport.swift",
    "AuthoringTypedLayoutTests.swift",
    "C04Support.swift",
    "C05Support.swift",
    "C06Support.swift",
    "ClasslessMiddlePolicyTests.swift",
    "CompatibilityDisplayEnvironmentTests.swift",
    "CompatibilityStretchSourceLayoutTests.swift",
    "DelimiterFenceRebuildTests.swift",
    "EmptyFractionSourceTests.swift",
    "FeatureDotlessTypedLayoutTests.swift",
    "FeatureTypedLayoutTests.swift",
    "FontStyleFixedNotationTests.swift",
    "FontStyleLayoutTests.swift",
    "GreekLayoutTests.swift",
    "IndexedRootTests.swift",
    "KaTeXLayoutTests.swift",
    "LiveSourceLayoutTests.swift",
    "OpenTypeDelimiterSourceTests.swift",
    "OpenTypeLiveLayoutTests.swift",
    "OpenTypeTraversalSourceTests.swift",
    "OpenTypeW18LiveTests.swift",
    "OpenTypeW23LiveTests.swift",
    "OperatorDelimiterLayoutTests.swift",
    "OrdinaryASCIITests.swift",
    "PreparedTransactionTests.swift",
    "RefinedDotlessConvergenceTests.swift",
    "ScopedBuiltinNameConvergenceTests.swift",
    "ScopedBuiltinNameCorrectionTests.swift",
    "SymbolGeometryTests.swift",
    "SymbolLayoutTests.swift",
    "SymbolLiveSourceTests.swift",
    "TableGeometryTests.swift",
    "TableRuleExtentRegressionTests.swift",
    "TableSourceLayoutTests.swift",
    "TableStretchLayoutTests.swift",
    "W23CommonEmptyFractionValidationTests.swift",
    "W23CompatibilityContextTests.swift",
    "W23RawDataLiteralContextTests.swift",
    "W24SourceNativeLayoutTests.swift",
    "W25SourceDelimiterLayoutTests.swift",
    "W26SourceDecorationLayoutTests.swift",
    "W26SourcePhysicalAccentTests.swift",
    "W26SourceResourceAccountingTests.swift",
    "W26SourceTableLayoutTests.swift",
]
#endif

let package = Package(
    name: "SwiftMathEngine",
    // Supported deployment floors: macOS 15 and iOS 18. Linux needs no entry and
    // builds the portable products. See Docs/PLATFORMS.md.
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SwiftMathBootstrap", targets: ["SwiftMathBootstrap"]),
        .library(name: "SwiftMathModel", targets: ["SwiftMathModel"]),
        .library(name: "SwiftMathNotation", targets: ["SwiftMathNotation"]),
        .library(name: "SwiftMathCatalog", targets: ["SwiftMathCatalog"]),
        .library(name: "SwiftMathEngine", targets: ["SwiftMathEngine"]),
        .library(name: "SwiftMathTeX", targets: ["SwiftMathTeX"]),
        .library(name: "SwiftMathMathML", targets: ["SwiftMathMathML"]),
        .library(name: "SwiftMathStructural", targets: ["SwiftMathStructural"]),
        .library(name: "SwiftMathLayout", targets: ["SwiftMathLayout"]),
        .library(name: "SwiftMathFixtureKit", targets: ["SwiftMathFixtureKit"]),
        .library(name: "SwiftMathFontData", targets: ["SwiftMathFontData"]),
        .library(name: "SwiftMathKaTeXResources", targets: ["SwiftMathKaTeXResources"]),
        .library(name: "SwiftMathOpenTypeResources", targets: ["SwiftMathOpenTypeResources"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.2.0")
    ],
    targets: [
        .target(name: "SwiftMathDigest", dependencies: [
            .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))
        ]),
        .target(name: "SwiftMathBootstrap", dependencies: ["SwiftMathDigest"]),
        .testTarget(name: "SwiftMathDigestTests", dependencies: ["SwiftMathDigest"]),
        .testTarget(name: "SwiftMathBootstrapTests", dependencies: ["SwiftMathBootstrap"]),
        .target(name: "SwiftMathModel", resources: [.process("Resources")]),
        .target(name: "SwiftMathNotation", dependencies: ["SwiftMathModel"]),
        .target(name: "SwiftMathCatalog", dependencies: ["SwiftMathModel", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "SwiftMathEngine", dependencies: ["SwiftMathModel"]),
        .target(name: "SwiftMathTeX", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathNotation"]),
        .target(name: "SwiftMathMathML", dependencies: ["SwiftMathModel", "SwiftMathCatalog"]),
        .target(name: "SwiftMathStructural", dependencies: ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathMathML"]),
        .target(name: "SwiftMathFontData", dependencies: ["SwiftMathModel", "SwiftMathDigest"]),
        .target(name: "SwiftMathKaTeXResources", resources: [.copy("Resources")]),
        .target(name: "SwiftMathOpenTypeResources", dependencies: ["SwiftMathModel", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "SwiftMathLayout", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathNotation"]),
        .target(name: "SwiftMathFixtureKit", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathNotation", "SwiftMathTeX", "SwiftMathLayout", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "SwiftMathContractFixtures", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathFixtureKit", "SwiftMathDigest"]),
        .testTarget(name: "SwiftMathFixtureKitTests", dependencies: ["SwiftMathFixtureKit", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathNotation", "SwiftMathMathML"]),
        .testTarget(name: "SwiftMathLayoutTests", dependencies: layoutTestDependencies, exclude: nativeLayoutExcludes),
        .testTarget(name: "SM0232Tests", dependencies: ["SwiftMathContractFixtures", "SwiftMathFixtureKit", "SwiftMathModel", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "SwiftMathFontDataTests", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathKaTeXResources", "SwiftMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "SwiftMathMathMLTests", dependencies: ["SwiftMathFixtureKit", "SwiftMathContractFixtures", "SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathNotation", "SwiftMathTeX", "SwiftMathMathML", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "SwiftMathTeXTests", dependencies: ["SwiftMathContractFixtures", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathNotation", "SwiftMathTeX", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "SwiftMathNotationTests", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathNotation"]),
        .testTarget(name: "SwiftMathFoundationContractTests", dependencies: ["SwiftMathEngine", "SwiftMathContractFixtures", "SwiftMathModel", "SwiftMathCatalog"], path: "Tests/SwiftMathContractTests"),
        .testTarget(name: "SwiftMathFoundationOpenTypeContractTests", dependencies: sharedTestDependencies, path: "Tests/SwiftMathOpenTypeSharedTests"),
        .testTarget(name: "SM02StructuralTests", dependencies: ["SwiftMathStructural", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathMathML"]),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "SwiftMathModel", "SwiftMathNotation", "SwiftMathCatalog"])
    ],
    swiftLanguageModes: [.v6]
)

// SwiftPM evaluates this manifest on the build host. Every Apple build, whether
// it targets macOS or iOS, runs on a macOS host, so these native products are
// available to macOS 15 and iOS 18 clients. Linux hosts resolve only the
// portable products above.
#if os(macOS)
package.products += [
    .library(name: "SwiftMathNativeContracts", targets: ["SwiftMathNativeContracts"]),
    .library(name: "SwiftMathAppleFonts", targets: ["SwiftMathAppleFonts"]),
    .library(name: "SwiftMathQuartz", targets: ["SwiftMathQuartz"]),
    .library(name: "SwiftMathNative", targets: ["SwiftMathNative"]),
    .library(name: "SwiftMathSwiftUI", targets: ["SwiftMathSwiftUI"])
]
package.targets += [
    .target(name: "SwiftMathNativeContracts", dependencies: ["SwiftMathModel"]),
    .target(name: "SwiftMathAppleFonts", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathNativeContracts", "SwiftMathKaTeXResources", "SwiftMathDigest"]),
    .target(name: "SwiftMathNativeContractFixtures", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathKaTeXResources"]),
    .testTarget(name: "SwiftMathNativeContractTests", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures"]),
    .testTarget(name: "SwiftMathAppleFontsTests", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathAppleFonts", "SwiftMathOpenTypeResources"]),
    .target(name: "SwiftMathQuartz", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts"]),
    .target(name: "SwiftMathNative", dependencies: ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathNotation", "SwiftMathMathML", "SwiftMathAppleFonts", "SwiftMathLayout", "SwiftMathQuartz", "SwiftMathOpenTypeResources", "SwiftMathNativeContracts"]),
    .testTarget(name: "SwiftMathQuartzTests", dependencies: ["SwiftMathQuartz", "SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures"]),
    .testTarget(name: "SwiftMathNativeTests", dependencies: ["SwiftMathNative", "SwiftMathModel", "SwiftMathOpenTypeResources", "SwiftMathNativeContracts", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathAppleFonts", "SwiftMathLayout", "SwiftMathNotation", "SwiftMathQuartz"]),
    .testTarget(name: "SwiftMathPinnedEvidenceTests", dependencies: ["SwiftMathContractFixtures"]),
    .target(name: "SwiftMathSwiftUI", dependencies: ["SwiftMathModel", "SwiftMathQuartz"]),
    .testTarget(name: "SwiftMathSwiftUITests", dependencies: ["SwiftMathModel", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures", "SwiftMathQuartz", "SwiftMathSwiftUI"])
]
#endif
