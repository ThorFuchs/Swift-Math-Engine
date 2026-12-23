# ADR 0005: Swift-Typography as the generic font backend

Status: accepted, 2026-12-22. Migration of engine issue #20, after the Stage B experiment ([#40](https://github.com/ThorFuchs/Swift-Math-Engine/pull/40)) that 1.1.0 ships behind `SWIFT_MATH_TYPOGRAPHY_OUTLINES`. The owner lifted the migration hold of #20 on 2026-12-22.

## Context

This package reads, shapes and draws its own fonts with two native backends: Core Text on Apple platforms and FreeType/HarfBuzz on Linux. [Swift-Typography](https://github.com/ThorFuchs/Swift-Typography) is the platform's shared typography backend with the same two backends. It does not depend on this package. Since 0.3.0 it accepts supplied font bytes with an exact identity (`OutlineFace(bytes:identity:)`: SHA-256, face index, PostScript name) and refuses anything else with a typed error, without a silent fallback.

Stage B checked the glyph contours on both platforms against 1.1.0: the native goldens unchanged, STIX Two and IBM Plex geometrically identical, KaTeX (TrueType) different only where FreeType's unscaled reader truncates implied on-curve points to whole font units.

## Decision

1. **The boundary.** Swift-Typography owns generic font work: face selection, glyph geometry, physical metrics and text shaping. This package keeps everything mathematical: the MATH table and its errata, KaTeX's logical metrics, stretchy constructions, layout, roles, the fonts it ships and its fallback policy (`.systemFonts` stays as it is). No parallel layout engine in Swift-Typography, no dependency from Swift-Typography on this package, no global correction or tolerance to make the two agree.
2. **In steps, each one a pull request with its own parity evidence.**
   - **M1, glyph contours (this step).** The contours of the pinned fonts come from Swift-Typography on both platforms: the FreeType renderer on Linux (SVG, PNG, PDF) and the SVG writer on Apple. Quartz keeps drawing with Core Text. Installed system fonts for text fallback stay on FreeType and Core Text. The Linux path checks that Swift-Typography's advance equals FreeType's for every glyph it draws.
   - **M2, glyph lookup and physical metrics.** cmap lookup, advances and ink of the pinned fonts from Swift-Typography, with the stored `glyf` boxes that Core Text reports as ink kept as the reference.
   - **M3, text shaping.** Text runs in the pinned text faces shaped by Swift-Typography instead of HarfBuzz directly (`HarfBuzzTextFace`, now `TypographyTextFace`) and Core Text directly (`OpenTypeStyledTextShaper`), with `TextScript.automatic`. On Apple platforms, advances, positions and the ascent, descent and x-height in points are computed from font units exactly as on Linux (each advance scaled by size/unitsPerEm, then summed). Core Text's own point values carried rounding noise in the last binary digits (324 units at 10 pt gave 3.2399999999999998); the macOS SVG of the formulas listed in `Tools/Migration/expected-coretext.txt` changes there, and `compare.py --expected` requires exactly that set. Path data is unchanged. Decided by the owner on 2026-12-22.
   - **M4, retire the duplicates.** Remove the generic readers this package then no longer needs: FreeType is opened only for installed fallback fonts, and the HarfBuzz module goes. Cairo stays the Linux raster and PDF writer, Quartz the Apple one; Core Text keeps verifying the pinned faces and finding fallback fonts.
3. **Asset custody is separate.** The fonts stay in this package with their hashes. Moving them to Swift-Fonts is its own decision (CT-F01).
4. **Releases.** Each step that changes output is released as a minor version, with the output change in the changelog.

## Consequences

- `SwiftMathNative` (and the CLI) depend on Swift-Typography `.upToNextMinor(from: "0.3.2")`, and through it on Swift-Fonts, whose core resource bundle (about 3.2 MB) comes with it. The portable products (`SwiftMathML`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF`, the language service) do not link it.
- M1 changes Linux output of the KaTeX fonts: implied on-curve points are exact (for example 95.5 font units instead of 95), at most 0.0207 pt at the corpus' sizes. STIX Two and IBM Plex output, all goldens and all Apple Quartz output are unchanged.

## Verification

`Tools/Migration/run.sh` (CI: `.github/workflows/migration.yml`) builds the released baseline (1.1.0) and the current checkout, runs the native golden gate and the renderer tests on the current checkout, and compares the SVG output of both builds on 407 formulas in all three fonts. STIX Two and IBM Plex must be geometrically identical; every KaTeX coordinate difference is listed.
