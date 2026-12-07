# SM06.1.1 — Linux SVG

Linux physical SVG uses the existing authenticated shared compilation, KaTeX or OpenType layout, display list and SVG serializer. It prepares the bundled, hash-verified KaTeX and STIX resources through an internal FreeType font owner. The owner checks the font digest, face index, PostScript name, glyph count, units per em and static configuration, and checks measured advances against the existing font data. It resolves glyph outlines without hinting, scales design coordinates to drawing points, and converts quadratic contours into cubic paths. Font handles remain in the scoped owner.

This software is based in part on the work of the FreeType Project.

The Linux build requires the system FreeType development package and `pkg-config` (on Debian or Ubuntu: `libfreetype6-dev` and `pkg-config`). The package links the system library; it does not vendor FreeType. FreeType is dual-licensed under the FreeType License and GPL. Distribution using the FreeType License must retain its license and the required FreeType attribution; distributors must review the obligations of the actual linked build and its dependencies. The bundled KaTeX and STIX font identities and notices are unchanged.

The portable provider is Linux-only in the package manifest. Apple retains the existing CoreText provider and does not acquire a FreeType dependency. The common viewport calculation is shared with the existing Quartz viewport. Structural products do not depend on the portable physical provider.

Linux currently supports SVG through the public API and `swift-math render --format svg --profile katex|opentype`. PNG and PDF remain explicitly unavailable. Arbitrary custom fonts and OpenType text layout are not supported on Linux in this increment. Existing unsupported mathematical cases still refuse rather than falling back to another layout or raster output. WASI remains deferred under CT-D10.

## Development checks

On Linux x86_64 in a GitHub Codespace, Swift 6.4.2 and Ubuntu FreeType `2.13.2+dfsg-1ubuntu0.2` passed 32 focused tests: five font-provider tests, three public SVG tests, four CLI tests and 20 structural regressions. The SVG tests exercise both profiles, caller macros, fractions, roots, scripts, operators, delimiters, accents, dimensions and refusal behavior. Separate CLI executions produced standalone SVG files for both profiles. This is development evidence, not release qualification or Linux ARM64 coverage.

A broader optional run also attempted two historical incremental-digest tests; both stopped in setup because the original restored fixtures were absent. Their assertions did not run. On macOS, 31 selected public API, SVG, CLI and SwiftUI tests passed. The FreeType provider was additionally compared locally with CoreText for the pinned KaTeX glyph and representative formula geometry; this does not establish pixel identity.

The subsequent ARM64 development checks are recorded in [SM06.1.2](../SM06.1.2/README.md).

The subsequent Linux PNG and PDF implementation is described in [SM06.2](../SM06.2/README.md).
