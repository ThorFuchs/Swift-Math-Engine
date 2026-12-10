// swift-tools-version: 6.4
import PackageDescription

var facadeDependencies: [Target.Dependency] = ["SwiftMathStructural", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]
#if os(macOS)
facadeDependencies.append(.target(name: "RhoeMathHeadless", condition: .when(platforms: [.macOS, .iOS])))
#endif
#if os(Linux)
facadeDependencies.append("SwiftMathFreeType")
#endif

var layoutTestDependencies: [Target.Dependency] = ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathNotation", "RhoeMathFontData", "RhoeMathOpenTypeResources", "RhoeMathLayout", "RhoeMathFixtureKit", "RhoeMathContractFixtures"]
var sharedTestDependencies: [Target.Dependency] = ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathFontData", "RhoeMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]
#if os(macOS)
layoutTestDependencies += ["RhoeMathAppleFonts", "RhoeMathNativeContracts"]
sharedTestDependencies += ["RhoeMathAppleFonts"]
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
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "SwiftMathEngine", targets: ["SwiftMathEngine"]),
        .executable(name: "swift-math", targets: ["SwiftMathCLI"]),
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
        .target(name: "SwiftMathEngine", dependencies: facadeDependencies),
        .target(name: "SwiftMathSVG", dependencies: ["RhoeMathModel"]),
        .testTarget(name: "SwiftMathSVGTests", dependencies: ["SwiftMathSVG", "RhoeMathModel", "RhoeMathContractFixtures"]),
        .executableTarget(name: "SwiftMathCLI", dependencies: ["SwiftMathEngine"]),
        .testTarget(name: "SwiftMathEngineTests", dependencies: ["SwiftMathEngine"]),
        .testTarget(name: "SwiftMathCLITests", dependencies: ["SwiftMathCLI"]),
        .target(name: "SwiftMathDigest", dependencies: [
            .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux, .wasi]))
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
        .target(name: "RhoeMathOpenTypeResources", dependencies: ["RhoeMathModel", "SwiftMathDigest", "RhoeMathKaTeXResources"], resources: [.process("Resources")]),
        .target(name: "RhoeMathLayout", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathNotation"]),
        .target(name: "RhoeMathFixtureKit", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", "RhoeMathLayout", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "RhoeMathContractFixtures", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathFixtureKit", "SwiftMathDigest"]),
        .testTarget(name: "RhoeMathFixtureKitTests", dependencies: ["RhoeMathFixtureKit", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathNotation", "RhoeMathMathML"]),
        .testTarget(name: "RhoeMathLayoutTests", dependencies: layoutTestDependencies, exclude: nativeLayoutExcludes),
        .testTarget(name: "SM0232Tests", dependencies: ["RhoeMathContractFixtures", "RhoeMathFixtureKit", "RhoeMathModel", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathFontDataTests", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathKaTeXResources", "RhoeMathOpenTypeResources", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathMathMLTests", dependencies: ["RhoeMathFixtureKit", "RhoeMathContractFixtures", "RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", "RhoeMathMathML", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathTeXTests", dependencies: ["RhoeMathContractFixtures", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation", "RhoeMathTeX", .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]),
        .testTarget(name: "RhoeMathNotationTests", dependencies: ["RhoeMathModel", "RhoeMathCatalog", "RhoeMathNotation"]),
        .testTarget(name: "RhoeMathFoundationContractTests", dependencies: ["RhoeMath", "RhoeMathContractFixtures", "RhoeMathModel", "RhoeMathCatalog"], path: "Tests/RhoeMathContractTests"),
        .testTarget(name: "RhoeMathFoundationOpenTypeContractTests", dependencies: sharedTestDependencies, path: "Tests/RhoeMathOpenTypeSharedTests"),
        .testTarget(name: "SM02StructuralTests", dependencies: ["SwiftMathStructural", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathMathML", "RhoeMathNotation"]),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "RhoeMathModel", "RhoeMathNotation", "RhoeMathCatalog"])
    ],
    swiftLanguageModes: [.v6]
)

#if os(macOS)
package.products += [
    .library(name: "SwiftMathUI", targets: ["SwiftMathUI"]),
    .library(name: "RhoeMathNativeContracts", targets: ["RhoeMathNativeContracts"]),
    .library(name: "RhoeMathAppleFonts", targets: ["RhoeMathAppleFonts"]),
    .library(name: "RhoeMathQuartz", targets: ["RhoeMathQuartz"]),
    .library(name: "SwiftMathQuartz", targets: ["RhoeMathQuartz"]),
    .library(name: "RhoeMathHeadless", targets: ["RhoeMathHeadless"]),
    .library(name: "SwiftMathNative", targets: ["RhoeMathHeadless"]),
    .library(name: "SwiftMathSwiftUI", targets: ["RhoeMathSwiftUI"])
]
package.targets += [
    .target(name: "SwiftMathUI", dependencies: ["SwiftMathEngine", "RhoeMathSwiftUI", "RhoeMathHeadless", "RhoeMathQuartz"]),
    .testTarget(name: "SwiftMathUITests", dependencies: ["SwiftMathUI", "SwiftMathEngine"]),
    .target(name: "RhoeMathNativeContracts", dependencies: ["RhoeMathModel"]),
    .target(name: "RhoeMathAppleFonts", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathNativeContracts", "RhoeMathKaTeXResources", "SwiftMathDigest"]),
    .target(name: "RhoeMathNativeContractFixtures", dependencies: ["RhoeMathModel", "RhoeMathNativeContracts", "RhoeMathContractFixtures", "RhoeMathKaTeXResources"]),
    .testTarget(name: "RhoeMathNativeContractTests", dependencies: ["RhoeMathModel", "RhoeMathNativeContracts", "RhoeMathContractFixtures", "RhoeMathNativeContractFixtures"]),
    .testTarget(name: "RhoeMathAppleFontsTests", dependencies: ["RhoeMathModel", "RhoeMathFontData", "RhoeMathAppleFonts", "RhoeMathOpenTypeResources"]),
    .target(name: "RhoeMathQuartz", dependencies: ["RhoeMathModel", "RhoeMathNativeContracts"]),
    .target(name: "RhoeMathHeadless", dependencies: ["RhoeMath", "RhoeMathModel", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathNotation", "RhoeMathMathML", "RhoeMathFontData", "RhoeMathAppleFonts", "RhoeMathLayout", "RhoeMathQuartz", "RhoeMathOpenTypeResources", "RhoeMathNativeContracts", "SwiftMathSVG"]),
    .testTarget(name: "RhoeMathQuartzTests", dependencies: ["RhoeMathQuartz", "RhoeMathModel", "RhoeMathNativeContracts", "RhoeMathContractFixtures", "RhoeMathNativeContractFixtures"]),
    .testTarget(name: "RhoeMathHeadlessTests", dependencies: ["RhoeMathHeadless", "RhoeMathModel", "RhoeMathOpenTypeResources", "RhoeMathNativeContracts", "RhoeMathCatalog", "RhoeMathTeX", "RhoeMathAppleFonts", "RhoeMathLayout", "RhoeMathNotation", "RhoeMathQuartz"]),
    .testTarget(name: "RhoeMathPinnedEvidenceTests", dependencies: ["RhoeMathContractFixtures"]),
    .target(name: "RhoeMathSwiftUI", dependencies: ["RhoeMathModel", "RhoeMathQuartz"]),
    .testTarget(name: "RhoeMathSwiftUITests", dependencies: ["RhoeMathModel", "RhoeMathContractFixtures", "RhoeMathNativeContractFixtures", "RhoeMathQuartz", "RhoeMathSwiftUI"])
]
#endif

#if os(Linux)
package.targets += [
    .systemLibrary(name: "CCairo", pkgConfig: "cairo", providers: [.apt(["libcairo2-dev"])]),
    .systemLibrary(name: "CHarfBuzz", pkgConfig: "harfbuzz", providers: [.apt(["libharfbuzz-dev"])]),
    .systemLibrary(name: "CFreeType", pkgConfig: "freetype2", providers: [.apt(["libfreetype6-dev"])]),
    .target(name: "SwiftMathFreeType", dependencies: ["CCairo", "CFreeType", "CHarfBuzz", "RhoeMathModel", "RhoeMathFontData", "RhoeMathCatalog", "RhoeMathKaTeXResources", "RhoeMathLayout", "RhoeMathNotation", "RhoeMathOpenTypeResources", "SwiftMathSVG", "SwiftMathDigest"]),
    .testTarget(name: "SwiftMathFreeTypeTests", dependencies: ["SwiftMathFreeType", "CCairo", "RhoeMathModel", "RhoeMathFontData", "RhoeMathKaTeXResources", "RhoeMathOpenTypeResources", "RhoeMathCatalog", "RhoeMathContractFixtures", "SwiftMathEngine"])
]
#endif
