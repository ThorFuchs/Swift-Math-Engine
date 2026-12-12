// swift-tools-version: 6.4
import PackageDescription

// KaTeX parity gate (Tools/Parity/parity.py), macOS only. It measures every
// sample formula with this engine's KaTeX-font backend and with KaTeX 0.19.1
// itself, run by Swift-KaTeX in WebKit and JavaScriptCore. A separate package,
// so that no client of the engine depends on WebKit or Swift-KaTeX.
let package = Package(
    name: "SwiftMathParity",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Math-Engine", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-KaTeX.git", exact: "0.5.0"),
    ],
    targets: [
        .executableTarget(name: "ParityProbe", dependencies: [
            .product(name: "SwiftMathNative", package: "Swift-Math-Engine"),
            .product(name: "KaTeX", package: "Swift-KaTeX"),
        ], path: "ParityProbe"),
    ],
    swiftLanguageModes: [.v6]
)
