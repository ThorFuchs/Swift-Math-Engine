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
    "AuthoringTestSupport.swift",
    "AuthoringTypedLayoutTests.swift",
    "C04Support.swift",
    "TableGeometryTests.swift",
    "TableRuleExtentRegressionTests.swift",
    "SourcePhysicalAccentTests.swift",
]
#endif

let package = Package(
    name: "SwiftMathEngine",
    // Supported deployment floors: macOS 15 and iOS 18. Linux needs no entry and
    // builds the portable products. See Docs/PLATFORMS.md.
    platforms: [.macOS(.v15), .iOS(.v18)],
    // The public surface is one source profile. SwiftMathML is the
    // portable TeX-to-MathML entry point; the native products below add
    // drawing on Apple platforms. Every other target is package-internal.
    products: [
        .library(name: "SwiftMathML", targets: ["SwiftMathML"]),
        .library(name: "SwiftMathLanguageService", targets: ["SwiftMathLanguageService"]),
        .library(name: "SwiftMathEditing", targets: ["SwiftMathEditing"]),
        .library(name: "SwiftMathReference", targets: ["SwiftMathReference"]),
        .library(name: "SwiftMathTypst", targets: ["SwiftMathTypst"]),
        .library(name: "SwiftMathOMML", targets: ["SwiftMathOMML"]),
        .library(name: "SwiftMathODF", targets: ["SwiftMathODF"])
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
        .target(name: "SwiftMathML", dependencies: ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathMathML"]),
        // Native Typst math from the same notation tree; portable like SwiftMathML.
        .target(name: "SwiftMathTypst", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX"]),
        .testTarget(name: "SwiftMathTypstTests", dependencies: ["SwiftMathTypst", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX"]),
        // Office Math (OMML) for Word documents from the same notation tree; portable like SwiftMathTypst.
        .target(name: "SwiftMathOMML", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX"]),
        .testTarget(name: "SwiftMathOMMLTests", dependencies: ["SwiftMathOMML", "SwiftMathModel"]),
        // OpenDocument formulas (MathML 3 with a StarMath annotation) from the same notation tree; portable like SwiftMathOMML.
        .target(name: "SwiftMathODF", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX"]),
        .testTarget(name: "SwiftMathODFTests", dependencies: ["SwiftMathODF", "SwiftMathModel"]),
        .target(name: "SwiftMathFontData", dependencies: ["SwiftMathModel", "SwiftMathDigest"]),
        .target(name: "SwiftMathKaTeXResources", resources: [.copy("Resources")]),
        .target(name: "SwiftMathOpenTypeResources", dependencies: ["SwiftMathModel", "SwiftMathDigest"], resources: [.process("Resources")]),
        .target(name: "SwiftMathLayout", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathNotation"]),
        // Portable SVG serialization of a laid-out display list.
        .target(name: "SwiftMathSVG", dependencies: ["SwiftMathModel"]),
        .testTarget(name: "SwiftMathSVGTests", dependencies: ["SwiftMathSVG", "SwiftMathModel", "SwiftMathContractFixtures"]),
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
        .target(name: "SwiftMathLanguageService", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX"],
                resources: [.process("Resources")]),
        .testTarget(name: "SwiftMathLanguageServiceTests", dependencies: ["SwiftMathLanguageService"]),
        // A formula editor's logic without UI, and KaTeX's documented examples.
        .target(name: "SwiftMathEditing", dependencies: ["SwiftMathLanguageService"]),
        .testTarget(name: "SwiftMathEditingTests", dependencies: ["SwiftMathEditing"]),
        .target(name: "SwiftMathReference", dependencies: ["SwiftMathModel"], resources: [.process("Resources")]),
        .testTarget(name: "SwiftMathReferenceTests", dependencies: ["SwiftMathReference"]),
        .testTarget(name: "SM02StructuralTests", dependencies: ["SwiftMathML", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathMathML"]),
        .testTarget(name: "SM02FoundationTests", dependencies: ["SwiftMathDigest", "SwiftMathModel", "SwiftMathNotation", "SwiftMathCatalog"]),
        // KaTeX coverage gate (Tools/Coverage/run.sh). Not a product.
        .executableTarget(name: "CoverageProbe", dependencies: ["SwiftMathML", "SwiftMathDigest"], path: "Tools/Coverage/Probe"),
        // Typst export gate (Tools/Coverage/typst.sh). Not a product.
        .executableTarget(name: "TypstCoverageProbe", dependencies: ["SwiftMathTypst", "SwiftMathDigest"], path: "Tools/Coverage/TypstProbe"),
        // OMML export gate (Tools/Coverage/omml.sh). Not a product.
        .executableTarget(name: "OMMLCoverageProbe", dependencies: ["SwiftMathOMML", "SwiftMathDigest"], path: "Tools/Coverage/OMMLProbe"),
        // ODF export gate (Tools/Coverage/odf.sh). Not a product.
        .executableTarget(name: "ODFCoverageProbe", dependencies: ["SwiftMathODF", "SwiftMathDigest"], path: "Tools/Coverage/ODFProbe")
    ],
    swiftLanguageModes: [.v6]
)

// SwiftPM evaluates this manifest on the build host. Every Apple build, whether
// it targets macOS or iOS, runs on a macOS host, so these native products are
// available to macOS 15 and iOS 18 clients. Linux hosts resolve only the
// portable products above.
// Stage B migration experiment (Swift-Math-Engine #20), off by default: with
// SWIFT_MATH_TYPOGRAPHY_OUTLINES set, the FreeType (Linux) and SVG (Apple) renderers take glyph contours of
// its own verified fonts from Swift-Typography's OutlineFace(bytes:identity:).
// Metrics, ink, MATH tables, layout and fallback stay in this package. The value
// is a Swift-Typography version, or a local checkout path for development.
let typographyOutlines = Context.environment["SWIFT_MATH_TYPOGRAPHY_OUTLINES"].flatMap { $0.isEmpty ? nil : $0 }

#if os(macOS)
package.products += [
    .library(name: "SwiftMathNative", targets: ["SwiftMathNative"]),
    .library(name: "SwiftMathSwiftUI", targets: ["SwiftMathSwiftUI"]),
    .executable(name: "swift-math", targets: ["SwiftMathCLI"])
]
package.targets += [
    .target(name: "SwiftMathNativeContracts", dependencies: ["SwiftMathModel"]),
    .target(name: "SwiftMathAppleFonts", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathNativeContracts", "SwiftMathKaTeXResources", "SwiftMathOpenTypeResources", "SwiftMathDigest"]),
    .target(name: "SwiftMathNativeContractFixtures", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathKaTeXResources"]),
    .testTarget(name: "SwiftMathNativeContractTests", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures"]),
    .testTarget(name: "SwiftMathAppleFontsTests", dependencies: ["SwiftMathModel", "SwiftMathFontData", "SwiftMathCatalog", "SwiftMathAppleFonts", "SwiftMathOpenTypeResources"]),
    .target(name: "SwiftMathQuartz", dependencies: ["SwiftMathModel", "SwiftMathNativeContracts"]),
    .target(name: "SwiftMathNative", dependencies: ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathNotation", "SwiftMathMathML", "SwiftMathAppleFonts", "SwiftMathLayout", "SwiftMathQuartz", "SwiftMathOpenTypeResources", "SwiftMathNativeContracts", "SwiftMathSVG"]
        + (typographyOutlines == nil ? [] : ["SwiftMathFontData", "SwiftMathKaTeXResources", "SwiftMathDigest",
                                              .product(name: "Typography", package: "Swift-Typography")]),
        swiftSettings: typographyOutlines == nil ? [] : [.define("SWIFT_MATH_TYPOGRAPHY_OUTLINES")]),
    .testTarget(name: "SwiftMathQuartzTests", dependencies: ["SwiftMathQuartz", "SwiftMathModel", "SwiftMathNativeContracts", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures"]),
    .testTarget(name: "SwiftMathNativeTests", dependencies: ["SwiftMathNative", "SwiftMathModel", "SwiftMathOpenTypeResources", "SwiftMathNativeContracts", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathAppleFonts", "SwiftMathLayout", "SwiftMathNotation", "SwiftMathQuartz"]),
    .testTarget(name: "SwiftMathPinnedEvidenceTests", dependencies: ["SwiftMathContractFixtures"]),
    .executableTarget(name: "SwiftMathCLI", dependencies: ["SwiftMathNative", "SwiftMathTypst", "SwiftMathOMML", "SwiftMathODF"]),
    .testTarget(name: "SwiftMathCLITests", dependencies: ["SwiftMathCLI"]),
    .target(name: "SwiftMathSwiftUI", dependencies: ["SwiftMathModel", "SwiftMathQuartz", "SwiftMathNative"]),
    .testTarget(name: "SwiftMathSwiftUITests", dependencies: ["SwiftMathModel", "SwiftMathContractFixtures", "SwiftMathNativeContractFixtures", "SwiftMathQuartz", "SwiftMathSwiftUI"]),
    // Native KaTeX coverage gate (Tools/Coverage/native.py). Not a product.
    .executableTarget(name: "NativeCoverageProbe", dependencies: ["SwiftMathNative", "SwiftMathModel", "SwiftMathDigest", "SwiftMathCatalog", "SwiftMathFontData", "SwiftMathAppleFonts", "SwiftMathOpenTypeResources", "SwiftMathKaTeXResources"], path: "Tools/Coverage/NativeProbe"),
    // Runtime qualification on macOS 15 and the iOS 18 Simulator (Tools/Qualification). Not a product.
    .executableTarget(name: "RuntimeQualificationProbe", dependencies: ["SwiftMathNative", "SwiftMathSwiftUI"],
                      path: "Tools/Qualification/Probe")
]
#endif

// Linux physical output: FreeType outlines and metrics, HarfBuzz text shaping
// and Cairo PNG/PDF. Apple platforms use Core Text and Quartz instead.
#if os(Linux)
package.products += [
    .library(name: "SwiftMathNative", targets: ["SwiftMathNative"]),
    .executable(name: "swift-math", targets: ["SwiftMathCLI"])
]
package.targets += [
    .executableTarget(name: "SwiftMathCLI", dependencies: ["SwiftMathNative", "SwiftMathTypst", "SwiftMathOMML", "SwiftMathODF"]),
    .testTarget(name: "SwiftMathCLITests", dependencies: ["SwiftMathCLI"]),
    // The same public FormulaRenderer as on Apple platforms, drawn with FreeType.
    .target(name: "SwiftMathNative", dependencies: ["SwiftMathEngine", "SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX",
        "SwiftMathMathML", "SwiftMathFreeType"]),
    .testTarget(name: "SwiftMathNativeLinuxTests", dependencies: ["SwiftMathNative"]),
    .systemLibrary(name: "CCairo", pkgConfig: "cairo", providers: [.apt(["libcairo2-dev"])]),
    .systemLibrary(name: "CHarfBuzz", pkgConfig: "harfbuzz", providers: [.apt(["libharfbuzz-dev"])]),
    .systemLibrary(name: "CFreeType", pkgConfig: "freetype2", providers: [.apt(["libfreetype-dev"])]),
    // Finds installed fonts for text characters that the selected fonts lack.
    .systemLibrary(name: "CFontconfig", pkgConfig: "fontconfig", providers: [.apt(["libfontconfig-dev"])]),
    .target(name: "SwiftMathFreeType", dependencies: ["CCairo", "CFontconfig", "CFreeType", "CHarfBuzz", "SwiftMathModel", "SwiftMathFontData",
        "SwiftMathCatalog", "SwiftMathKaTeXResources", "SwiftMathLayout", "SwiftMathNotation", "SwiftMathOpenTypeResources",
        "SwiftMathSVG", "SwiftMathDigest", "SwiftMathTeX", "SwiftMathEngine"]
        + (typographyOutlines == nil ? [] : [.product(name: "Typography", package: "Swift-Typography")]),
        swiftSettings: typographyOutlines == nil ? [] : [.define("SWIFT_MATH_TYPOGRAPHY_OUTLINES")]),
    .testTarget(name: "SwiftMathFreeTypeTests", dependencies: ["SwiftMathFreeType", "CCairo", "SwiftMathModel", "SwiftMathFontData",
        "SwiftMathKaTeXResources", "SwiftMathOpenTypeResources", "SwiftMathCatalog", "SwiftMathContractFixtures"]),
    // Linux native coverage against the golden corpus (Tools/Coverage/freetype.sh). Not a product.
    .executableTarget(name: "FreeTypeCoverageProbe", dependencies: ["SwiftMathFreeType", "SwiftMathModel", "SwiftMathDigest"],
                      path: "Tools/Coverage/FreeTypeProbe")
]
#endif

if let typographyOutlines {
    package.dependencies.append(typographyOutlines.hasPrefix("/")
        ? .package(path: typographyOutlines)
        : .package(url: "https://github.com/ThorFuchs/Swift-Typography.git", exact: Version(stringLiteral: typographyOutlines)))
}
