# Platforms

This is the current platform statement for the package.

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
| macOS | 15 | `SwiftMathML`, `SwiftMathNative`, `SwiftMathSwiftUI`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF` |
| iOS | 18 | `SwiftMathML`, `SwiftMathNative`, `SwiftMathSwiftUI`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF` |
| Linux | Any Swift 6.4 Linux platform with FreeType, HarfBuzz and Cairo | `SwiftMathML`, `SwiftMathNative`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF` |

tvOS, watchOS, visionOS, Windows and Android are not supported. The manifest does not declare them, and no build of them is checked.

### Portable product

`SwiftMathML` converts TeX to Presentation MathML with `MathMLEngine`. It and the internal modules behind it use only Swift and Foundation. On Apple platforms, SHA-256 comes from CryptoKit. On Linux it comes from Apple's `swift-crypto` package.

### Native products

`SwiftMathNative` renders SVG, PDF, PNG and MathML with `FormulaRenderer`, and the `swift-math` executable puts it on the command line. `SwiftMathSwiftUI` adds `MathView`, which draws KaTeX input directly, and `RenderedFormulaView`, which shows a rendered PDF; it re-exports `SwiftMathNative`.

On macOS and iOS, `SwiftMathNative` uses CoreText, CoreGraphics, ImageIO and UniformTypeIdentifiers. On Linux the same public API reads, shapes and outlines the fonts it ships with Swift-Typography (HarfBuzz and FreeType, [ADR 0005](ADR-0005-TYPOGRAPHY-BACKEND.md)) and draws with Cairo (PNG and PDF), found through `pkg-config`; FreeType reads installed fallback fonts; fontconfig finds installed fonts for text characters that the math fonts lack; on Debian and Ubuntu install `libfreetype-dev`, `libharfbuzz-dev`, `libcairo2-dev`, `libfontconfig-dev` and `pkg-config`. Supplied OpenType fonts (`MathFontResources.supplied`) are not yet accepted on Linux.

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
| `Swift-Typography` | `.upToNextMinor(from: "0.3.1")` | `SwiftMathNative` and the CLI, all platforms |
| `Swift-Fonts` | via `Swift-Typography` | `SwiftMathNative` and the CLI, all platforms |

SwiftPM resolves these packages on every platform, including Apple platforms where `swift-crypto` is not linked. The portable products do not link Swift-Typography ([ADR 0005](ADR-0005-TYPOGRAPHY-BACKEND.md)).

## Verification

The `CI` workflow runs on every pull request and on every commit to `main`. The Linux jobs always run. Each macOS job runs only when the change touches what it checks, for example the native renderer for the native coverage gate (`Scripts/CI/changed-areas.py`); a run started by hand runs all of them.

- **Linux:** Swift 6.4.2 in a digest-pinned container. It builds and tests the package, then builds an external client with `platforms: [.macOS(.v15), .iOS(.v18)]` against the portable products (`SwiftMathML`, `SwiftMathNative`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF`) and calls their public API. The coverage job also renders the whole corpus with FreeType in all three fonts and compares every accepted input with the golden drawings recorded on macOS (`Tools/Coverage/freetype.sh`), and exports the corpus as Typst and compiles it with the pinned Typst CLI (`Tools/Coverage/typst.sh`), exports it as OMML and validates it against the ECMA-376 schemas (`Tools/Coverage/omml.sh`), and exports it as OpenDocument formulas, validates them against the MathML 3 and ODF 1.4 schemas and lets LibreOffice read every StarMath annotation (`Tools/Coverage/odf.sh`).
- **macOS:** Xcode 27. It builds and tests the package. It then builds the same external client against all products, using only their public API. It checks that the engine's modules compile for `macos15.0` and for nothing newer, and it builds the client for the generic iOS Simulator with an iOS 18.0 target.

What CI proves: a macOS 15 / iOS 18 client resolves and compiles the full product graph, and the public API is enough to render a formula.

The `Runtime qualification` workflow runs the engine on the floor operating systems, for pull requests and on `main` when the change touches the code the probes run. It builds probes with Xcode 27 for a macOS 15 and an iOS 18 target and runs them on a `macos-15` runner: once on macOS itself, once in the oldest iOS 18 Simulator runtime installed there. Each probe runs the MathML coverage gate, the native coverage gate in all three fonts against the golden corpus, and the output and SwiftUI checks (`Tools/Qualification`).

What the qualification proves: the engine runs and draws the whole coverage corpus correctly on macOS 15 and in the iOS 18 Simulator. The last run used macOS 15.8.3 (24H241) and the iOS 18.5 Simulator.

What it does not prove: execution on an iPhone or iPad, or on the earliest point releases (macOS 15.0, iOS 18.0), which no hosted runner offers. The engine uses no API newer than the floors, which the compile checks above enforce.
