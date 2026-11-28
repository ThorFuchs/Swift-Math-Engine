// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "SwiftMathEngine",
    platforms: [.macOS("27.0")],
    products: [.library(name: "SwiftMathBootstrap", targets: ["SwiftMathBootstrap"])],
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
        .testTarget(name: "SwiftMathBootstrapTests", dependencies: ["SwiftMathBootstrap"])
    ],
    swiftLanguageModes: [.v6]
)
