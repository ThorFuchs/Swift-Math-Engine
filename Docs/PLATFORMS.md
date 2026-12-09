# Platforms

This is the current platform statement for the package. The milestone records under `Docs/SM*` describe what was true when each milestone was qualified. They are kept unchanged as history, and some of them still name macOS 27.

## Toolchain

| Requirement | Value |
| --- | --- |
| Swift tools version | 6.4 |
| Language mode | Swift 6 |
| Compiler for building | Swift 6.4 (Xcode 27 on Apple hosts) |

The compiler requirement concerns the machine that builds the package. It does not limit the operating systems the package runs on.

## Deployment floors

| Platform | Minimum | Products |
| --- | --- | --- |
| macOS | 15 | All products |
| iOS | 18 | All products |
| Linux | Any Swift 6.4 Linux platform | Portable products only |

tvOS, watchOS, visionOS, Windows and Android are not supported. The manifest does not declare them, and no build of them is checked.

### Portable products

`SwiftMathTeX`, `SwiftMathMathML`, `SwiftMathStructural`, `SwiftMathLayout`, `SwiftMathFontData`, `SwiftMathKaTeXResources`, `SwiftMathOpenTypeResources` and the model, catalog and notation products use only Swift and Foundation. On Apple platforms, SHA-256 comes from CryptoKit. On Linux it comes from Apple's `swift-crypto` package.

### Native products

`SwiftMathNative`, `SwiftMathQuartz`, `SwiftMathSwiftUI`, `SwiftMathAppleFonts` and `SwiftMathNativeContracts` use CoreText, CoreGraphics, ImageIO, UniformTypeIdentifiers and SwiftUI. SwiftPM evaluates the manifest on the build host, and every macOS or iOS build runs on a macOS host. So these products exist for macOS and iOS clients and are absent on Linux.

A cross-platform client should depend on the native products only inside its own `#if os(macOS)` manifest block, or in a separate Apple-only package.

The newest Apple APIs the sources use are:

| API | Introduced |
| --- | --- |
| `ContentUnavailableView` (SwiftUI) | macOS 14, iOS 17 |
| `Mutex` (Synchronization, tests only) | macOS 15, iOS 18 |
| `ImageRenderer` (SwiftUI, tests only) | macOS 13, iOS 16 |
| `Canvas`, `GraphicsContext.withCGContext` | macOS 12, iOS 15 |
| `UTType` | macOS 11, iOS 14 |

All of them are within the declared floors. Because no source carries `@available` annotations, the compiler rejects any newer API at the declared floor.

## Dependencies

| Package | Requirement | Linked on |
| --- | --- | --- |
| `swift-crypto` | 5.2.0 exactly | Linux |
| `swift-asn1` | via `swift-crypto` | Linux |

SwiftPM resolves both packages on every platform, including Apple platforms where they are not linked.

## Verification

The `CI` workflow runs on every push:

- **Linux:** Swift 6.4.2 in a digest-pinned container. It builds and tests the package, then builds an external client with `platforms: [.macOS(.v15), .iOS(.v18)]` against every portable product.
- **macOS:** Xcode 27. It builds and tests the package. It then builds the same external client against every portable and native product. It checks that the engine's modules compile for `macos15.0` and for nothing newer, and it builds the client for the generic iOS Simulator with an iOS 18.0 target.

What CI proves: a macOS 15 / iOS 18 client resolves and compiles the full product graph.

What CI does not yet prove: execution on a machine actually running macOS 15 or iOS 18. Tests run on the macOS 27 host. Runtime qualification on the floor operating systems is open release work.
