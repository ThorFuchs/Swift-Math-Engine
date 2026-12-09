# Swift Math Engine

**Native mathematical compilation, structured notation and rendering in Swift.**

Swift Math Engine compiles supported TeX input into validated mathematical notation, from which applications can derive MathML, mathematical layout and native artwork. It separates compilation, notation, font resources, layout and presentation, allowing consumers to select the products they need.

[Architecture](Docs/SM00/ARCHITECTURE.md) · [Platforms](Docs/PLATFORMS.md) · [Qualification records](Docs/SM02.4.3-R1/README.md) · [Licence](LICENSE)

## Development status

This is a public development repository. No versioned package release has been published. The implementation and qualification records cover defined notation and layout profiles; they do not establish complete TeX, KaTeX or MathML compatibility.

The engine concerns mathematical notation and its presentation, not symbolic algebra or numerical equation solving.

## Package products

| Product | Responsibility |
| --- | --- |
| `SwiftMathTeX` | TeX compilation |
| `SwiftMathStructural` | Structural compilation and export without the native rendering closure |
| `SwiftMathMathML` | MathML projection for selected profiles |
| `SwiftMathLayout` | Mathematical layout and display geometry |
| `SwiftMathNative` | Headless artwork and export requests on macOS and iOS |
| `SwiftMathQuartz` | Native drawing and vector PDF output |
| `SwiftMathSwiftUI` | Optional native SwiftUI presentation |

The [SwiftPM manifest](Package.swift) records the current products, their actual target names and platform conditions. Product aliases retain their underlying Swift module names during migration.

## Development and verification

The package builds with Swift 6.4 (Xcode 27 on Apple hosts) and supports these deployment floors:

| Platform | Minimum | Products |
| --- | --- | --- |
| macOS | 15 | All products |
| iOS | 18 | All products |
| Linux | Swift 6.4 | Portable products (TeX, MathML, structural, layout, font data and resources) |

Native artwork, Quartz and SwiftUI products need Apple frameworks and are absent on Linux. The [platform statement](Docs/PLATFORMS.md) lists the products per platform, the API requirements behind the floors, and what CI verifies.

Use a clean checkout and the documented toolchain. Consult the [platform statement](Docs/PLATFORMS.md), [Actions](https://github.com/ThorFuchs/Swift-Math-Engine/actions) and [external-client dependency admission record](Docs/SM02.4.3-R1/README.md) for precise source identities, platform scope, limitations and verification procedures.

A stable installation example will follow a qualified versioned release. Development branches and historical test receipts must not be interpreted as release admission.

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
