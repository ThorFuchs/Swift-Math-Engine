# ADR 0002: Typst as an output profile

Status: accepted, 2026-12-13. Extends the output profiles of [ADR 0001](ADR-0001-ONE-GRAMMAR.md).

## Context

Documents written in Markdown or Typst and typeset by Typst need their formulas as Typst math. An image of a formula does not take the document's font, does not scale with it, and cannot be searched or copied. Typst's own math syntax differs from TeX in grammar, in the classes of symbols and in spacing, so a textual rewrite of the TeX source misses macros, `\def` and everything KaTeX infers from context.

A domain analysis before the implementation mapped every construct of KaTeX 0.19.1 to Typst 0.15.1 with a prototype on the coverage corpus. All 40,824 corpus inputs had a Typst form that compiles; about 95 % of them looked the same as in KaTeX.

## Decision

1. **A new product, `SwiftMathTypst`.** `TypstMathEngine` renders the validated notation tree that the other outputs use, not the source. It reads the same grammar, macros and render options, on every platform.
2. **KaTeX's look is the default.** The exporter reconciles Typst's atom classes and spacing with TeX's: it demotes classes as TeX does, writes explicit spaces where Typst's automatic spacing differs, sizes `\big` delimiters to KaTeX's heights, places limits as KaTeX does, and sets matrix and environment cells in the style KaTeX uses. The glyph shapes come from the document's math font.
3. **Fidelity is reported per formula.** A construct without an exact Typst form (commutative diagrams, `\vphantom`, under-accents, segment and group decorations, a few fraction and table variants) is exported as close as Typst allows and reported as a warning with its source span; the result is `approximate`. `TypstExportPolicy.strict` turns every approximation into a failure, so that a host can use an image instead.
4. **Equation numbers belong to the document.** Typst numbers whole equations. `\tag` is not part of the body: a single tag is returned to the host, and the tags of several lines are dropped with a warning.
5. **No code in the output.** The output is embedded as trusted Typst source. `#` appears only in fixed templates of the exporter (`#h`, `#box`, `#context`, lengths, colours and a few others); text from the formula appears only as escaped characters and strings. Links from `\href` and `\url` need an explicit option.
6. **One pinned Typst version.** The output is written for `TypstMathEngine.typstVersion` (0.15.1). A new Typst version is a deliberate change of that constant, the CI download and the golden corpus.
7. **Font presets.** `TypstFontPreset` pairs each of the engine's fonts with text, heading and code families: IBM Plex (Plex Serif, Plex Sans, Plex Mono, Plex Math), STIX (STIX Two Text, Source Sans 3, Source Code Pro, STIX Two Math), and New Computer Modern with its math font for the KaTeX look, which is built into Typst.

## Verification

- `Tools/Coverage/typst.sh` exports the whole corpus, compiles every output with the pinned Typst CLI and only its embedded fonts, and fails on an error, a warning, a missing output or a `#` outside the templates.
- `Docs/Coverage/ledger-typst.json` records, per corpus surface, documentation example and fixture, how many inputs are exact, approximate or rejected. A change in either direction fails until the ledger is updated in the same commit.
- `Docs/Coverage/golden/typst.txt` holds a hash of every output, as the golden corpus of ADR 0001 does for the other targets.
- `Tests/Fixtures/Typst/mapping.json` holds reviewed mappings of single constructs, checked by unit tests.

At acceptance, 39,290 of 40,824 outputs (96.2 %) and 1,386 of 1,456 documentation examples (95.2 %) are exact.

## Consequences

- The Typst export ships in 1.0.0-rc.2 (decided 2026-12-14, in place of the planned 1.1.0): it is additive and was merged before the release candidate. It adds a product, `Diagnostic.Component.typst`, and the CLI format `typst`; nothing else in the public API changes.
- A change to the notation tree now also shows in the Typst golden corpus.
- The approximations are the list of what Typst cannot yet express. Each one that a later Typst version can express exactly moves out of the ledger's approximate column when the pinned version is raised.
