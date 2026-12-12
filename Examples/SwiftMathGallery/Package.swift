// swift-tools-version: 6.0
import PackageDescription

// SwiftMath Gallery: every example of KaTeX's documentation, drawn live by
// SwiftMath on macOS, iPadOS and iOS. The library holds the whole app; the
// macOS executable runs it with `swift run`, and App/SwiftMathGallery.xcodeproj
// runs it on iPad, iPhone and Mac. The engine is this repository, by path.
let package = Package(
    name: "SwiftMathGallery",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SwiftMathGallery", targets: ["SwiftMathGallery"]),
        .executable(name: "swift-math-gallery", targets: ["SwiftMathGalleryMac"])
    ],
    dependencies: [
        .package(name: "Swift-Math-Engine", path: "../..")
    ],
    targets: [
        .target(name: "SwiftMathGallery", dependencies: [
            .product(name: "SwiftMathSwiftUI", package: "Swift-Math-Engine")
        ], resources: [.process("Resources")]),
        .executableTarget(name: "SwiftMathGalleryMac", dependencies: ["SwiftMathGallery"])
    ],
    swiftLanguageModes: [.v6]
)
