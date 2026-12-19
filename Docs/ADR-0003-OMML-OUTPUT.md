# ADR 0003: Office Math (OMML) as an output profile

Status: accepted, 2026-12-19. Extends the output profiles of [ADR 0001](ADR-0001-ONE-GRAMMAR.md), next to Typst ([ADR 0002](ADR-0002-TYPST-OUTPUT.md)).

## Context

A document platform that writes Word files (`.docx`) needs its formulas as Office Math Markup Language (OMML, ECMA-376 Part 1, §22.1), the math that Word stores and edits. An image of a formula cannot be edited in Word, does not take the document's math font and cannot be searched. A converter from TeX source text misses macros, `\def` and everything KaTeX infers from context.

OMML touches no font data: Word typesets it with its own math engine and the document's math font. The export therefore does not depend on the OpenType and font code whose extraction into a shared typography package is on hold (engine issue #20), and was approved before that hold ends.

## Decision

1. **A new product, `SwiftMathOMML`.** `OMMLEngine` renders the validated notation tree that the other outputs use, on every platform, with the same grammar, macros and render options. Its diagnostics use the new `Diagnostic.Component.omml` and feature ids `omml.*`. The CLI writes it with `--format omml`.
2. **Exact means the same structure.** Office Math has its own spacing and glyphs. A formula is `exact` when its structure, characters, scripts, limits, fences, alphabets and colours are those of KaTeX; spacing and glyph shapes come from Word. Constructs without an OMML form (negative space, explicit math classes, size commands, commutative diagrams, laps, raised boxes and a few decorations and table variants) are exported as close as OMML allows and reported with their source spans; the result is `approximate`. `OMMLExportPolicy.strict` turns every approximation into a failure.
3. **Strings, not a document model.** The result is an `m:oMath` element and, for display formulas, an `m:oMathPara` around it, without namespace declarations. The document declares `OMMLDocument.namespaces` once. A contract between the formula provider and a DOCX writer (relationship ids, images, numbering) belongs to the writer, not to this package. `m:jc` is written only for `fleqn`; otherwise the document's defaults apply.
4. **Word's editing model.** Pre-scripts written as `{}_a^b X` are an `m:sPre` on the following character, because Word shows an empty base as a placeholder box (seen in Word on 2026-12-19); scripts on an empty base with nothing to attach to keep the empty base. An n-ary operator or a function takes its operand up to the next relation, binary operator, punctuation or closing bracket outside its own brackets, so that Word edits `\int_0^1 f(x)\,dx` as one integral. `aligned`, `align` and `gather` become an `m:eqArr` with `&` alignment points (at most 64 rows, as Word allows; longer ones are a matrix); a literal `\&` in such an array becomes the full-width ＆, since Word reads every `&` there as alignment. Alphabets (`\mathbb`, `\mathcal`, `\boldsymbol`, …) become Unicode math alphanumerics, which survive LibreOffice and converters; plain upright and bold letters use `m:sty`.
5. **Equation numbers belong to the document.** `\tag` is not part of the OMML. A single tag is returned to the writer; the tags of several lines are dropped with a warning.
6. **No markup from the source.** Elements and attributes come only from a closed vocabulary of the exporter; the formula's text appears only as escaped character data, and characters XML cannot hold are dropped. Links need an explicit option and are returned as a target for the writer's `w:hyperlink`.
7. **Fallbacks are the writer's.** When a strict render fails, the writer chooses the fallback, such as an image with the TeX source as alternative text.

## Verification

- `Tools/Coverage/omml.sh` exports the whole corpus and validates every output, placed in a `w:document` paragraph, against the transitional ECMA-376 schemas (as mirrored by python-docx, pinned by commit and SHA-256, with a local `xml.xsd`). It also fails on the rules Word adds to the schemas (no `m:oMath` inside another, no `w:br` in math, at most 64 rows in `m:eqArr`), on a namespace declaration, and on any element or attribute outside the exporter's vocabulary.
- `Docs/Coverage/ledger-omml.json` records, per corpus surface, documentation example, fixture and KaTeX test, whether its inputs are exact or approximate. A change in either direction fails until the ledger is updated in the same commit.
- `Docs/Coverage/golden/omml.txt` holds a hash of every output.
- `Tests/Fixtures/OMML/mapping.json` holds reviewed mappings of single constructs, checked by unit tests, with tests for strictness, links, tags, escaping and determinism.

At acceptance, all 41,406 accepted corpus inputs are valid, 36,200 of them (87.4 %) exact, and 1,227 of the 1,456 documentation examples.

## Consequences

- The OMML export is additive: a product, `Diagnostic.Component.omml` and the CLI format `omml`. It ships in the next minor release; nothing else in the public API changes.
- A change to the notation tree now also shows in the OMML golden corpus.
- Rendering in Word itself is not checked by CI. Before a release, a sample document with the mapping fixtures is opened in Word (first done on 2026-12-19: every case as intended except the placeholder box of an empty pre-script base, which led to `m:sPre`); LibreOffice's import is informational, since it drops several OMML features (colours, border boxes, `&` in equation arrays).
