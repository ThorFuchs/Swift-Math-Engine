# SM06.2 — Linux PNG and PDF

Linux exports PNG and PDF alongside SVG through `MathEngine.png`, `MathEngine.pdf`, and the scoped `MathEngine.withLayout` API. A multi-output request compiles once, lays out once, and replays the same authenticated display list while the verified FreeType font owner remains open. Cairo draws the existing glyph outlines, paths, transforms, clips and rules; it does not perform mathematical layout or resolve fonts independently. Output snapshots do not retain native handles. The Apple CoreText and Quartz rendering paths are unchanged.

The CLI uses the same public API:

```sh
swift-math render input.tex --format png --profile katex -o output.png
swift-math render input.tex --format pdf --profile opentype -o output.pdf
```

PNG defaults to two pixels per point and a transparent background. Library callers can select a scale in `(0, 8]`. The existing pixel budget applies, each dimension is limited to 16,384 pixels, and encoded Cairo output is bounded to 256 MiB. PDF dimensions and PNG dimensions derive from the same layout viewport as SVG; rasterization may differ at antialiased edges. PDF metadata can vary between runs, so byte-for-byte equality is not guaranteed.

Linux development and runtime environments need the system FreeType and Cairo libraries. On Ubuntu, install `libfreetype6-dev`, `libcairo2-dev` and `pkg-config` to build. The package links these system libraries and does not vendor them. FreeType is dual-licensed under the FreeType License and GPL; Cairo is available under LGPL 2.1 or MPL 1.1. Distributors must retain the applicable licenses and notices, provide required FreeType attribution, and review the obligations of their actual linked builds and dependencies. See [SM06.1.1](../SM06.1.1/README.md) for the font identities and attribution.

Existing limitations remain: arbitrary custom fonts and OpenType text layout are not supported on Linux, and WASI is deferred under CT-D10. Physical export still requires the source macro compilation mode; unsupported inputs are not silently rendered through another backend.

## Development verification

Swift 6.4.2 with Cairo 1.18.0 and FreeType 2.13.2 passed the same 39 selected tests on Linux ARM64 and x86_64. The selection covers the existing structural and SVG regressions, both physical profiles, CLI file and binary-stdout output, font identities, transparent empty output, raster bounds, transforms, clipping and recovery after failures. The full selection and the final additional controls were run separately; the count is unique tests, not the sum of repeated executions. On macOS, the existing SVG selection and the expanded CLI selection passed ten unique tests using the unchanged Apple renderer.

An independent ARM64 SwiftPM consumer using only `import SwiftMathEngine` rendered SVG, PNG and PDF for both profiles from one retained compilation. It used the local development source; its fresh resolution selected Swift Crypto 5.2.0 and SwiftASN1 1.7.6, while the repository's tracked SwiftASN1 pin remains 1.7.5.

For `\frac{x}{\sqrt{2}}+y^2`, both architecture PNG files matched byte for byte. Independent PDF parsing found matching page bounds and decoded page-content streams, and Poppler rasterization produced matching pixels. PDF file hashes differed and their creation-time metadata differed; the comparison does not assert that every other byte difference is metadata. Both PDF pages and PNGs were visually inspected. These are finite development checks, not release qualification.
