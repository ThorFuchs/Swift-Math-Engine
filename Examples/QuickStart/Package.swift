// swift-tools-version: 6.4
import PackageDescription

// The smallest program that uses Swift Math Engine: one formula as MathML,
// Typst, SVG, PNG and PDF. It depends on this repository by path; in your own
// package, write
//   .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", from: "1.1.1")
let package = Package(
    name: "QuickStart",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(name: "Swift-Math-Engine", path: "../..")
    ],
    targets: [
        .executableTarget(name: "QuickStart", dependencies: [
            .product(name: "SwiftMathML", package: "Swift-Math-Engine"),
            .product(name: "SwiftMathNative", package: "Swift-Math-Engine"),
            .product(name: "SwiftMathTypst", package: "Swift-Math-Engine")
        ])
    ],
    swiftLanguageModes: [.v6]
)
