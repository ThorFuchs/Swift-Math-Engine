# Stage B: glyph contours from Swift-Typography (#20)

An isolated migration experiment, off by default. With
`SWIFT_MATH_TYPOGRAPHY_OUTLINES=<version or checkout path>` the package links
Swift-Typography and takes the **glyph contours** of its own pinned fonts from
`OutlineFace(bytes:identity:)`:

- Linux: `FreeTypeOutlineFont.observe` (KaTeX, STIX Two, IBM Plex faces).
- Apple: `SVGFontOutlines.resolve`, the SVG writer's contour source.

The same verified bytes are handed over with the admitted resource's SHA-256,
face index and PostScript name; Swift-Typography refuses anything else with a
typed error, which Math reports as a `ContractError`. Installed system fonts
(text fallback) are not pinned bytes and stay on FreeType / CoreText.

Everything else stays in this package: KaTeX logical metrics, physical advances
and ink, MATH tables and constants, stretchy assembly, layout, roles, the
fallback policy. On Linux the Stage B path also checks that Swift-Typography's
advance equals FreeType's for every glyph it draws. No asset moves; without the
variable the build and its output are unchanged.

Run `bash Tools/StageB/run.sh 0.3.0` (or a local Swift-Typography checkout
path). CI: `.github/workflows/stage-b.yml`.

## What changes

Swift-Typography reports TrueType implied on-curve points (the midpoint of two
off-curve points) exactly, for example 95.5 font units. Math's FreeType reader
takes them from `FT_Outline_Decompose` on an unscaled outline, which truncates
them to whole units (95). So on Linux the KaTeX faces (TrueType) move by half a
font unit at those points, and the cubic control points derived from them by a
third or two thirds of that. STIX Two and IBM Plex are CFF faces without implied
points and must stay geometrically identical. Swift-Typography also omits the
closing line that returns to a contour's start before `Z`; `compare.py` drops
it on both sides, since `Z` draws it.
