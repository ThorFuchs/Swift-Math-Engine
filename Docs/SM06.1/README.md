# SM06.1 — SVG development increment

> **Current RC1 scope:** macOS, iOS/iPadOS and Linux. WASI is deferred under [CT-D10](../CT-D10/README.md); the WASI observations below are retained as historical evidence.

`MathEngine.svg(_:options:)` returns standalone SVG text from a retained `CompiledMath`. `MathPhysicalOutput.svg` also participates in `withLayout`, so SVG, PDF and PNG may be produced from one existing physical layout while the native resource owner is alive.

```swift
import SwiftMathEngine

let engine = MathEngine()
let expression = try engine.compile(#"\frac{x}{\sqrt{2}}+y^2"#)
var options = MathLayoutOptions()
options.profile = .kaTeXCompatible // or .openTypeMath
options.foreground = MathColor(red: 0.1, green: 0.2, blue: 0.6)
let svg = try engine.svg(expression, options: options)
let outputs = try engine.withLayout(expression, options: options,
                                    outputs: [.svg, .pdf, .png(pixelsPerPoint: 2)]) { $0 }
```

```sh
swift-math render input.tex --format svg -o formula.svg
printf '%s' '\frac{x}{2}' | swift-math render - --format svg --profile katex > formula.svg
```

The CLI defaults to the existing OpenType profile; `--profile opentype` and `--profile katex` select explicitly. MathML remains a separate structural route.

The serializer visits the existing `DisplayList`, preserving its operation order, transforms, clipping, paths, rules, glyph positions, viewport and baseline. It emits path outlines, not browser text or raster images. Glyph paths are obtained inside the existing verified native font callback: the expected resource, binary identity receipt, PostScript name, size, glyph count and units per em are checked. Empty verified glyphs may emit no path; a glyph with ink but no vector outline fails rather than falling back to raster or a system font. SVG paths retain font digest and glyph identifiers as inspection metadata. Output bytes and outline work have explicit bounds.

The serializer target imports Foundation and RhoeMathModel, without AppKit, SwiftUI, CoreText or Quartz. It was built with the Swift 6.4.2 WASI SDK as a **build-only** check. The current font-data module reads SFNT metrics and MATH tables and detects CFF or glyf outline formats, but does not expose a portable glyph-outline decoder. Consequently, the current physical SVG path resolves outlines with CoreText on supported Apple builds; on Linux and WASI the public physical route remains unavailable. No WASI runtime support is implied by compilation. As with the existing PDF and PNG facade, physical export currently requires source macro mode; the plain compiler mode is explicitly unsupported for physical output.

The display-list schema currently carries a single foreground paint, not per-node color, gradients or strokes. `MathLayoutOptions.foreground` selects the shared sRGB foreground for SVG, PDF and PNG. SVG serialization preserves the existing fill paths, transforms and clips; it does not add unsupported color commands to the mathematical language. Font selection remains pinned and existing custom-font identity restrictions apply.

The local macOS checks cover both KaTeX-compatible and OpenType MATH profiles, caller macros, fractions, roots, scripts, operators, stretchy delimiters, accents, malformed input, empty geometry, colors, nested transforms, clipping, font/glyph identities and shared SVG/PDF/PNG display-list equality. Rasterization of one generated example was inspected independently: both profiles matched their PNG dimensions; KaTeX ink bounds matched, and OpenType's bounds differed by one pixel vertically. Pixel identity is not claimed. Linux, iOS and WASI runtime execution were not performed.

A broad local selection passed 98 XCTest methods and one existing Swift Testing Core check before the final viewport-scale and CLI-profile refinements. The final focused SVG/CLI selection passed 11 XCTest methods; subsequent focused glyph-identity, transform, empty-text and real shared-layout checks also passed. The external SwiftPM consumer using `SwiftMathEngine` built and ran. The earlier M05 setup failures were not rerun or reclassified.
