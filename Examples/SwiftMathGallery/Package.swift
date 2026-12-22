// swift-tools-version: 6.4
import PackageDescription

// SwiftMath Gallery: every example of KaTeX's documentation, drawn live by
// SwiftMath on macOS, iPadOS and iOS. The library holds the whole app; the
// macOS executable runs it with `swift run`, and App/SwiftMathGallery.xcodeproj
// runs it on iPad, iPhone and Mac. The engine is this repository, by path;
// the playground's editor is Swift-Highlight's CodeEditor, its editing logic
// is the engine's SwiftMathEditing and its catalogue SwiftMathReference.
let package = Package(
    name: "SwiftMathGallery",
    platforms: [.macOS(.v27), .iOS(.v27)],
    products: [
        .library(name: "SwiftMathGallery", targets: ["SwiftMathGallery"]),
        .executable(name: "swift-math-gallery", targets: ["SwiftMathGalleryMac"])
    ],
    dependencies: [
        .package(name: "Swift-Math-Engine", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Highlight.git", from: "1.5.1")
    ],
    targets: [
        .target(name: "SwiftMathGallery", dependencies: [
            .product(name: "SwiftMathSwiftUI", package: "Swift-Math-Engine"),
            .product(name: "SwiftMathEditing", package: "Swift-Math-Engine"),
            .product(name: "SwiftMathReference", package: "Swift-Math-Engine"),
            .product(name: "SwiftHighlight", package: "Swift-Highlight"),
            .product(name: "SwiftHighlightSwiftUI", package: "Swift-Highlight"),
            .product(name: "SwiftHighlightEditor", package: "Swift-Highlight")
        ], resources: [.process("Resources/Brand.xcassets")]),
        .executableTarget(name: "SwiftMathGalleryMac", dependencies: ["SwiftMathGallery"]),
        .testTarget(name: "SwiftMathGalleryTests", dependencies: [
            "SwiftMathGallery",
            .product(name: "SwiftMathEditing", package: "Swift-Math-Engine"),
            .product(name: "SwiftMathReference", package: "Swift-Math-Engine")
        ])
    ],
    swiftLanguageModes: [.v6]
)
