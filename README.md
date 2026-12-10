# Swift Math Engine

**Native mathematical compilation, structured notation and rendering in Swift.**

Swift Math Engine compiles supported TeX input into validated mathematical notation, from which applications can derive MathML, mathematical layout and native artwork. It separates compilation, notation, font resources, layout and presentation, allowing consumers to select the products they need.

[Architecture](Docs/SM00/ARCHITECTURE.md) · [Platforms](Docs/PLATFORMS.md) · [Qualification records](Docs/SM02.4.3-R1/README.md) · [Licence](LICENSE)

## Development status

`0.1.0` is an early development release. Its public API may change in any `0.x` minor release. The implementation and qualification records cover defined notation and layout profiles; they do not establish complete TeX, KaTeX or MathML compatibility.

The engine concerns mathematical notation and its presentation, not symbolic algebra or numerical equation solving.

## Installation

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", from: "0.1.0")
```

| Product | Platforms | Entry point |
| --- | --- | --- |
| `SwiftMathStructural` | macOS 15, iOS 18, Linux | `MathMLEngine`: TeX to Presentation MathML |
| `SwiftMathNative` | macOS 15, iOS 18 | `HeadlessEngine`: TeX to PDF, PNG or MathML |
| `SwiftMathSwiftUI` | macOS 15, iOS 18 | `MathDisplayListView`; re-exports `SwiftMathNative` |

All other modules are internal to the package.

## Usage

```swift
import SwiftMathStructural

let document = try MathMLEngine().render(#"x^2 + \frac{1}{\sqrt{x}}"#, mode: .display)
print(document.markup)      // <math ...>
print(document.stylesheet)  // CSS that the markup expects
```

```swift
import SwiftMathSwiftUI

let result = try HeadlessEngine().render(
    HeadlessRequest(tex: #"\frac{1}{\sqrt{x}}"#, mode: .display, output: .pdf(.openType)))
if let pdf = result.nativePDF {
    MathDisplayListView(artifact: pdf, accessibilityDescription: "One over the square root of x")
}
```

Native output has three backends:

- `.kaTeXFonts`: the KaTeX fonts.
- `.openType`: STIX Two Math and STIX Two Text.
- `.ibmPlex`: IBM Plex Math and IBM Plex Serif.

Both OpenType backends draw `\textsf` and `\texttt` in IBM Plex Sans and IBM Plex Mono. All fonts are packaged and pinned by hash. IBM Plex comes unmodified from [IBM/plex](https://github.com/IBM/plex) under the SIL Open Font License.

### Source profile

There is one public source profile. It tries the engine's grammars in a fixed order: the standard math grammar first, then the macro grammars (`\def`, user macros, KaTeX's built-in macros, structures and symbols), and for inline formulas the text grammars. The first grammar that accepts the source and completes the output wins. If an accepted source fails in MathML export or, for native output, in projection or layout, the next grammar is tried. A source that every grammar rejects fails with the diagnostics of the standard, macro and text grammars. Errors in the request, the resources or drawing do not fall back.

## Development and verification

The package builds with Swift 6.4 (Xcode 27 on Apple hosts) and supports these deployment floors:

| Platform | Minimum | Products |
| --- | --- | --- |
| macOS | 15 | All products |
| iOS | 18 | All products |
| Linux | Swift 6.4 | `SwiftMathStructural` |

The native and SwiftUI products need Apple frameworks and are absent on Linux. The [platform statement](Docs/PLATFORMS.md) lists the products per platform, the API requirements behind the floors, and what CI verifies.

Use a clean checkout and the documented toolchain. Consult the [platform statement](Docs/PLATFORMS.md), [Actions](https://github.com/ThorFuchs/Swift-Math-Engine/actions) and [external-client dependency admission record](Docs/SM02.4.3-R1/README.md) for precise source identities, platform scope, limitations and verification procedures.

Run the test suite with `bash Scripts/CI/test.sh`. It restores the test fixtures first, which a bare `swift test` does not. Historical test receipts must not be interpreted as release admission.

## Licence

Original project code is licensed under [Apache-2.0](LICENSE). Imported and bundled components, including font and notation resources, retain their applicable licence and notice requirements. See the [rights and notices record](Docs/SM02.4.3/RightsAndNotices.md).

## Related projects

The engine is part of an independent Swift document and publishing ecosystem. The following are related capabilities, not mandatory dependencies:

- [Swift-MD](https://github.com/ThorFuchs/Swift-MD) — modular Markdown compilation.
- [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) — Markdown parsing and typed syntax trees.
- [Swift-KaTeX](https://github.com/ThorFuchs/Swift-KaTeX) — mathematical formula rendering.
- [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) — diagram rendering.
- [Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) — exact data interchange.

Maintained by [Thorsten Fuchs](https://github.com/ThorFuchs).
