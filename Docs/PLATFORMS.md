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
| macOS | 15 | `SwiftMathStructural`, `SwiftMathNative`, `SwiftMathSwiftUI` |
| iOS | 18 | `SwiftMathStructural`, `SwiftMathNative`, `SwiftMathSwiftUI` |
| Linux | Any Swift 6.4 Linux platform with FreeType, HarfBuzz and Cairo | `SwiftMathStructural`, `SwiftMathNative` |

tvOS, watchOS, visionOS, Windows and Android are not supported. The manifest does not declare them, and no build of them is checked.

### Portable product

`SwiftMathStructural` converts TeX to Presentation MathML with `MathMLEngine`. It and the internal modules behind it use only Swift and Foundation. On Apple platforms, SHA-256 comes from CryptoKit. On Linux it comes from Apple's `swift-crypto` package.

### Native products

`SwiftMathNative` renders SVG, PDF, PNG and MathML with `HeadlessEngine`, and the `swift-math` executable puts it on the command line. `SwiftMathSwiftUI` adds `MathView`, which draws KaTeX input directly, and `MathDisplayListView`, which shows a rendered PDF; it re-exports `SwiftMathNative`.

On macOS and iOS, `SwiftMathNative` uses CoreText, CoreGraphics, ImageIO and UniformTypeIdentifiers. On Linux the same public API draws with FreeType (outlines and ink), HarfBuzz (text shaping) and Cairo (PNG and PDF), found through `pkg-config`; on Debian and Ubuntu install `libfreetype-dev`, `libharfbuzz-dev`, `libcairo2-dev` and `pkg-config`. Supplied OpenType fonts (`HeadlessOpenTypeResources.supplied`) are not yet accepted on Linux.

Both engines read the same pinned fonts. FreeType reports ink as Core Text does (the stored `glyf` box for TrueType faces, the control box for CFF faces), so both produce the same display list for every accepted input.

`SwiftMathSwiftUI` needs SwiftUI and exists for macOS and iOS clients only. A cross-platform client should depend on it inside its own `#if os(macOS)` manifest block, or in a separate Apple-only package.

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
| `swift-crypto` | `from: "5.2.0"` (5.2.0 up to, not including, 6.0.0) | Linux |
| `swift-asn1` | via `swift-crypto` | Linux |

SwiftPM resolves both packages on every platform, including Apple platforms where they are not linked.

## Verification

The `CI` workflow runs on every push:

- **Linux:** Swift 6.4.2 in a digest-pinned container. It builds and tests the package, then builds an external client with `platforms: [.macOS(.v15), .iOS(.v18)]` against `SwiftMathStructural` and `SwiftMathNative` and calls their public API. The coverage job also renders the whole corpus with FreeType on all three backends and compares every accepted input with the golden drawings recorded on macOS (`Tools/Coverage/freetype.sh`).
- **macOS:** Xcode 27. It builds and tests the package. It then builds the same external client against all three products, using only their public API. It checks that the engine's modules compile for `macos15.0` and for nothing newer, and it builds the client for the generic iOS Simulator with an iOS 18.0 target.

What CI proves: a macOS 15 / iOS 18 client resolves and compiles the full product graph, and the public API is enough to render a formula.

What CI does not yet prove: execution on a machine actually running macOS 15 or iOS 18. Tests run on the macOS 27 host. Runtime qualification on the floor operating systems is open release work.
