# Shared OpenType text shaping

The existing CoreText shaper on Apple and the Linux HarfBuzz shaper produce
source-bound runs for the same `OpenTypeSharedTextLayout`. The Linux shaper
uses the same hash-verified font bytes as the FreeType outline provider. The
shared result carries the selected face, glyph IDs, positions, advances, UTF-16
cluster offsets, ink bounds and typographic ascent/descent. Cluster offsets are
joined to authenticated notation leaves and their source spans. Font handles
remain inside the synchronous owner and are closed after display-list replay.

The supported OpenType text face inventory is STIX Two Text 2.13b171, all with
1000 units per em and exact PostScript identity:

| Face | SHA-256 |
| --- | --- |
| Regular | `c4864ca6ec071c2d31d0d8309001faa1ee3517fffb53a31a405a697b71f52ca1` |
| Bold | `7ef76c666a6704f76ed3fa27bcdda55b36e558b5c2c93b49b03d854db96bdeb5` |
| Italic | `cd64481fd10b69469074a3a8172fb5a22cb4116941d8aceafb8c77756b563df8` |
| Bold Italic | `90e88f2ac79d6c00a5ce2d8446bfdf9457aed6afc1159cde33262979d82c8586` |

STIX Two Math remains the independent pinned math face. The bundled STIX text
faces do not include a sans-serif or monospace face. The OpenType text owner
rejects those selections, and does not fall back to a system face. KaTeX's
own profile continues to use its separately pinned sans-serif and monospace
faces. Existing font licenses and names are unchanged.

Linux uses the system HarfBuzz library, resolved with `pkg-config`. Ubuntu's
`libharfbuzz-dev` supplies the headers; the observed development version was
8.3.0. HarfBuzz's primary license is MIT; the distribution package includes
additional component notices, which distributors should review alongside
FreeType and Cairo. No library or font binaries are added to this repository.

The bundled math face has no italic, italic-sans or fraktur digit alphabet
corresponding to the selected KaTeX physical faces. Those digit projections
continue to refuse rather than use an unrelated font. Public output reports
them as typed unsupported errors. Combining marks and the complete text-symbol
and accent inventory remain constrained by the existing authenticated parser
and projection policies; the shaping backend alone does not grant them.
