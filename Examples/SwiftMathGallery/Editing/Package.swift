// swift-tools-version: 6.4
import PackageDescription

// The playground's editing logic, apart from SwiftUI: what the editor
// underlines and colours, what accepting a suggestion does to the text, and
// how UTF-16 offsets map to string indices. It builds wherever the engine's
// portable products do, so its tests run on Linux and on macOS 15, while the
// gallery itself needs macOS 27.
let package = Package(
    name: "SwiftMathGalleryEditing",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SwiftMathGalleryEditing", targets: ["SwiftMathGalleryEditing"])
    ],
    dependencies: [
        .package(name: "Swift-Math-Engine", path: "../../..")
    ],
    targets: [
        .target(name: "SwiftMathGalleryEditing", dependencies: [
            .product(name: "SwiftMathLanguageService", package: "Swift-Math-Engine")
        ]),
        .testTarget(name: "SwiftMathGalleryEditingTests", dependencies: ["SwiftMathGalleryEditing"])
    ],
    swiftLanguageModes: [.v6]
)
