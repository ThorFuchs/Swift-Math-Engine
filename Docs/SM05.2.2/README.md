# Mathematical alphabet digit projection

The pinned KaTeX 0.19.1 font registrations and the authenticated font recipe
inventory resolve the ten ASCII digits as follows. `\frak` is the reference
alias of `\mathfrak`. The logical text of each recipe remains the original
ASCII digit; its physical face is distinct and must not be discarded.

| Command | Exact bundled face | SHA-256 | Glyph IDs 0–9 |
| --- | --- | --- | --- |
| `\mathit` | `KaTeX_Main-Italic` | `0d85ae7cc30f23790a7f1a58c4a112fdca8aae769b6ba11429af1d98b1b6cb3a` | 18–27 |
| `\mathsfit` | `KaTeX_SansSerif-Italic` | `3931dd81faed86ba021bb2bbdc36f5bed9a38d6b4f4077aca59b265aa1b02083` | 19–28 |
| `\mathfrak`, `\frak` | `KaTeX_Fraktur-Regular` | `1e6f9579e90e2cac37f8f60a597c436e075c114385652b7cbeb0dec0421291b3` | 16–25 |

The KaTeX-compatible profile uses its existing selected recipes. The OpenType
profile retains STIX mathematical geometry and uses a separately authenticated
combined resource closure for these exact three bundled faces. It inserts the
verified digit glyphs and their original metrics into the existing physical
layout and display list. Adjacent Main-Italic digits retain the pinned
text-family italic-correction rule. This does not select a system font or
change the canonical notation. The earlier single-STIX projection continues to reject
these recipes, so it cannot silently erase their physical font intent. The
combined path works both with and without authenticated text in the expression.
The reused KaTeX compatibility owner validates its complete selected inventory
at preparation time; only these three faces enter the mixed display-list closure.

Only exact selected digit recipes are admitted. A modified recipe, missing
resource, missing glyph or unrelated face is refused. Original source and macro
contributors remain attached to the digit node. Font resource binaries and
notices are unchanged. This does not generalize custom-font support or admit
other previously unsupported alphabet/Unicode mappings.
