# Migration parity: Swift-Typography as the font backend (#20)

[ADR 0005](../../Docs/ADR-0005-TYPOGRAPHY-BACKEND.md) moves generic font work
to Swift-Typography in steps. Each step is checked against the released
baseline with `bash Tools/Migration/run.sh [baseline tag, default 1.1.0]`
(CI: `.github/workflows/migration.yml`):

1. builds `swift-math` from the baseline tag (a git worktree) and from this checkout;
2. runs this platform's native golden gate on this checkout (FreeType goldens on
   Linux, Core Text ledgers on macOS) and the renderer tests;
3. renders 407 formulas (`cases.json` plus a fixed corpus sample without `\ce` and `\pu`, which 1.1.0 rejects) as SVG in the
   katex, stix and plex fonts with both builds and compares them (`compare.py`).
   Everything outside the path data must be byte-identical, and both builds must
   accept and reject the same inputs. STIX Two and IBM Plex must be geometrically
   identical; every KaTeX coordinate difference is counted.

## M1: glyph contours

The contours of the pinned fonts come from `OutlineFace(bytes:identity:)` with
the admitted resource's SHA-256, face index and PostScript name:

- Linux: `FreeTypeOutlineFont.observe` (KaTeX, STIX Two, IBM Plex faces), which
  also checks that Swift-Typography's advance equals FreeType's.
- Apple: `SVGFontOutlines.resolve`, the SVG writer's contour source.

Installed system fonts (text fallback) are not pinned bytes and stay on FreeType
and Core Text. Metrics, ink, MATH tables, layout and fallback stay in this package.

Swift-Typography reports TrueType implied on-curve points (the midpoint of two
off-curve points) exactly, for example 95.5 font units. FreeType's unscaled
`FT_Outline_Decompose` truncates them to whole units (95). So on Linux the KaTeX
faces (TrueType) move by half a font unit at those points, and the cubic control
points derived from them by a third or two thirds of that. STIX Two and IBM Plex
are CFF faces without implied points and stay identical. Swift-Typography also
omits the closing line that returns to a contour's start before `Z`;
`compare.py` drops it on both sides, since `Z` draws it.
