# Swift-Math-Engine

[![Status: in development](https://img.shields.io/badge/status-in%20development-orange)](https://github.com/ThorFuchs/Swift-Math-Engine/releases)
[![CI](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/sm02-4-3-linux.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/sm02-4-3-linux.yml)
[![macOS CI](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/sm02-4-3-macos.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/sm02-4-3-macos.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

A Swift-native mathematics engine for compiling mathematical notation, structural export, layout and native artwork. The project separates TeX interpretation, mathematical models, font resources, layout, drawing and presentation so that each consumer can select its own output without introducing a second document grammar.

**Development status:** no versioned package release has been published. The current qualification includes finite supported notation and layout profiles, not a claim of complete TeX, KaTeX or MathML compatibility. The main-branch CI badges reflect the actual workflows; the external-client admission recovery remains under review in [PR #13](https://github.com/ThorFuchs/Swift-Math-Engine/pull/13). Do not use a green candidate run as a release or final-main receipt.

## Package products

| Product | Responsibility |
| --- | --- |
| `SwiftMathTeX` | TeX compilation |
| `SwiftMathStructural` | Composition of structural compilation and export |
| `SwiftMathMathML` | MathML projection for selected profiles |
| `RhoeMathLayout` | Mathematical layout |
| `SwiftMathNative` | Headless artwork and export requests on Apple build hosts |
| `SwiftMathQuartz` | Native drawing and vector PDF output |
| `SwiftMathSwiftUI` | Optional native SwiftUI presentation of produced outcomes |

See the [manifest](Package.swift) for the actual targets, platform conditions and dependency requirements. The current manifest uses Swift tools 6.4 and declares macOS 27.0; the portable core is also exercised on Linux. No macOS 15, iOS or general cross-platform runtime promise is made by this README.

## Development and verification

Use a clean checkout and the documented Swift toolchain for development. The separate Linux and macOS workflows record the source and dependency identities, tests and conservation evidence. Consult the current [pull requests](https://github.com/ThorFuchs/Swift-Math-Engine/pulls) and [Actions](https://github.com/ThorFuchs/Swift-Math-Engine/actions) for qualification status. A published stable installation example will follow a qualified versioned release.

## License

The project's own source is licensed under [Apache-2.0](LICENSE). Imported and bundled components, including font and notation resources, retain their applicable license and notice requirements. Consult the repository's license and provenance records; the project license is not a blanket relicensing of third-party resources.

## Related projects

Independent public libraries in the Swift document and publishing ecosystem. The links describe related capabilities, not mandatory package dependencies.

| Project | Focus |
| --- | --- |
| [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) | GFM parsing, typed Markdown ASTs, source positions and rendering. |
| [Swift-MD](https://github.com/ThorFuchs/Swift-MD) | Markdown-to-HTML compilation and document export adapters. |
| [Swift-MD-Adapters](https://github.com/ThorFuchs/Swift-MD-Adapters) | Generated SwiftPM distribution of SwiftMD adapters. |
| [Swift-HTML](https://github.com/ThorFuchs/Swift-HTML) | HTML parsing, querying and DOM transformation. |
| [Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) | Source-code tokenization, HTML and native text highlighting. |
| [Swift-KaTeX](https://github.com/ThorFuchs/Swift-KaTeX) | TeX formula rendering and SwiftUI vector PDF artwork. |
| [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) | Mermaid diagram rendering and SwiftUI vector PDF/SVG artwork. |
| [Swift-Typst](https://github.com/ThorFuchs/Swift-Typst) | Embedded Typst compilation and PDF generation. |
| [SwiftUI-SpeechWaveform](https://github.com/ThorFuchs/SwiftUI-SpeechWaveform) | Native SwiftUI waveform for read-aloud and audio playback. |
