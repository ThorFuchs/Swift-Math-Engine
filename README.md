# Swift Math Engine

Swift Math Engine is a Swift package for compiling mathematical TeX into a retained expression and exporting structural MathML or physical SVG, PNG and PDF. This branch is a development baseline, not a release or a claim of complete KaTeX compatibility.

## Products

- `SwiftMathEngine` provides `MathEngine`, compilation options, caller-supplied macros, typed diagnostics, MathML and physical output.
- `SwiftMathUI` provides an Apple-platform `MathView` that accepts a compiled expression. The inherited `SwiftMathSwiftUI` product remains available for compatibility.
- `swift-math` provides `check`, `render` and `version` commands.
- `SwiftMathStructural` and the inherited `RhoeMath` products remain available for existing consumers.

The compiler and canonical notation are shared by both physical layout profiles. Apple rendering uses CoreText and Quartz; Linux rendering uses HarfBuzz for OpenType text shaping, FreeType for outlines and Cairo for raster/PDF output. Both consume the shared display list. Presentation MathML does not require physical font loading. MathML Core is an explicit, bounded policy and can reject expressions it cannot represent.

The macro-aware compiler supports the pinned KaTeX extensible `\x…` arrow family with upper and optional lower labels, including the three source-registered mhchem arrows. Both layout profiles use the original fixed-end vector shapes with their own label metrics; the existing 400-em vector envelope remains enforced. Presentation MathML is available for these arrows. The current MathML Core policy rejects their attachment notation with a typed unsupported error, and the pinned parser profile rejects `\displaylimits`.

## Swift example

```swift
import SwiftMathEngine

let engine = MathEngine()
var compileOptions = MathCompileOptions()
compileOptions.macroSet = MathMacroSet([
    .init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller.half")
])
let expression = try engine.compile(#"\sqrt{\half{x}}"#, options: compileOptions)
let presentation = try engine.presentationMathML(expression)
let core = try engine.mathMLCore(expression)

var layout = MathLayoutOptions()
layout.profile = .kaTeXCompatible
let outputs = try engine.withLayout(expression, options: layout,
                                    outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
```

`expression` is retained and reused; `outputs` contains immutable bytes and layout metadata. A complete standalone package, including a `SwiftMathUI` example, is in [Examples/SwiftMathConsumer](Examples/SwiftMathConsumer).

## CLI

```sh
swift run swift-math check input.tex
swift run swift-math render input.tex --format mathml -o output.mathml --stylesheet output.css
swift run swift-math render input.tex --format svg --profile katex -o output.svg
swift run swift-math render input.tex --format png --profile opentype -o output.png
swift run swift-math render input.tex --format pdf --profile katex -o output.pdf
```

Use `-` or omit the input file to read standard input. Generated output goes to standard output unless `-o` is given; diagnostics go to standard error. The CLI uses the same public engine API.

## Dependencies and current limits

The package uses Swift 6.4 and pins Swift Crypto 5.2.0. Its tracked `Package.resolved` pins SwiftASN1 1.7.5; a separately resolved external consumer has also been observed with SwiftASN1 1.7.6. A consumer's resolution is separate from the repository lockfile.

Linux builds of `SwiftMathEngine` require FreeType, HarfBuzz and Cairo development files and `pkg-config`. On Ubuntu, install `libfreetype6-dev`, `libharfbuzz-dev`, `libcairo2-dev` and `pkg-config`. The package links these system libraries without vendoring them. HarfBuzz is predominantly MIT licensed; consult the installed distribution package notices for its component licenses. FreeType is dual-licensed under the FreeType License and GPL; Cairo is available under LGPL 2.1 or MPL 1.1. Distributors must review the applicable licenses and notices, including FreeType attribution. Bundled KaTeX and STIX resources retain their existing identities and notices; see [SM06.1.1](Docs/SM06.1.1/README.md) and [SM06.2](Docs/SM06.2/README.md).

Physical export currently requires source macro compilation mode. Linux OpenType text layout and arbitrary custom OpenType-MATH fonts remain unsupported; supplied fonts are subject to the existing pinned-identity rules. Foreground color is currently an output-wide option, not a per-node style. iOS/iPadOS integration and expanded mathematical and MathML Core coverage remain development work. WASI is deferred under [CT-D10](Docs/CT-D10/README.md).

The [integrated baseline and remaining work](Docs/SM08.0/README.md) record the branch ancestry, platform evidence and outstanding product gaps.
