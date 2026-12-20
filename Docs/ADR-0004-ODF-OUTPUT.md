# ADR 0004: OpenDocument formulas (ODF 1.4) as an output profile

Status: accepted, 2026-12-20. Extends the output profiles of [ADR 0001](ADR-0001-ONE-GRAMMAR.md), next to Typst ([ADR 0002](ADR-0002-TYPST-OUTPUT.md)) and Office Math ([ADR 0003](ADR-0003-OMML-OUTPUT.md)).

## Context

A document platform that writes OpenDocument files (`.odt`, ODF 1.4, OASIS Standard of 6 October 2025) needs its formulas as ODF formula objects, which LibreOffice opens and edits. ODF stores formulas as MathML: a formula object is a sub-document whose root is `math:math` (media type `application/vnd.oasis.opendocument.formula`), and a flat document may hold `math:math` directly in a `draw:object`. The ODF 1.4 schema allows any markup inside `math:math`; its conformance text still names the MathML 2.0 schema, while the reference itself is unversioned since OFFICE-4148.

The engine's MathML output is not enough on its own. It is MathML 3 for browsers and depends on its CSS (text styles, negative-margin spaces, cell alignment). More importantly, LibreOffice 24.2 imports MathML only in part: it drops accents, overlines, braces, the limits of `\lim` and font variants, even for MathML that LibreOffice wrote itself. When a `math` element carries an `annotation` with `encoding="StarMath 5.0"`, LibreOffice reads that annotation instead and shows the formula as intended (checked with LibreOffice 24.2 on 2026-12-20).

Like OMML, the export touches no font data: the office application typesets the formula with the document's math font. It does not depend on the OpenType and font code on hold under engine issue #20, and was approved on 2026-12-20 as a carve-out from that hold, like ADR 0003.

## Decision

1. **A new product, `SwiftMathODF`.** `ODFEngine` renders the validated notation tree that the other outputs use, on every platform, with the same grammar, macros and render options. Its diagnostics use the new `Diagnostic.Component.odf` and feature ids `odf.*`. The CLI writes it with `--format odf`.
2. **One formula, three forms.** The result is one MathML `math` element whose `semantics` holds MathML 3 presentation markup, a `StarMath 5.0` annotation and an `application/x-tex` annotation with the source. Both the MathML and the StarMath are written from one presentation tree of the exporter, so they cannot disagree. Other readers take the MathML; LibreOffice takes the StarMath.
3. **An interchange profile of MathML, written by the exporter.** The MathML is MathML 3 without CSS, classes, `data-*` or attributes outside the standard: alphabets as `mathvariant` or math alphanumerics, spaces as `mspace`, large operators with `largeop` and `movablelimits`, table alignments as `columnalign`. The exporter writes it itself rather than as a new target of the shared MathML exporter: that exporter is tuned for KaTeX's look in browsers and is frozen at its revision, and a separate writer leaves the existing MathML output, its goldens and its parity unchanged. (The analysis had proposed a target of the shared exporter; this is the one deviation from it.)
4. **StarMath as LibreOffice reads it.** Keywords follow LibreOffice 24.2's token table (`starmath/source/parse5.cxx`). Function names are written with `func`, which reads any word as a name, even one that spells a keyword. Reserved characters are escaped (`\{`, `\langle`) or quoted; a backslash before a closing quote gets a word joiner (U+2060), since `\"` is an escaped quote. Relations and binary operators get `{}` placeholders where KaTeX allows a missing operand. Colours are written as `color rgb`, since `color hex` lexes `9E034E` as a number. Sizes are relative in StarMath, so absolute KaTeX sizes are converted against the enclosing size.
5. **Exact means the same structure.** A formula is `exact` when its structure, characters, scripts, limits, fences, alphabets and colours are those of KaTeX in both forms; spacing and glyphs come from the office application. Constructs without a StarMath form (negative space, explicit math classes, labelled arrows, commutative diagrams, laps, raised and framed boxes, a few decorations and table variants, `\dfrac` and `\tfrac`) are exported as close as StarMath allows and reported with their source spans; the result is `approximate`. Where MathML can say more, such as a frame or a background, the MathML keeps it. `ODFExportPolicy.strict` turns every approximation into a failure.
6. **Strings, not a package.** The result is the `math` element, which declares the MathML namespace itself, and `contentXML`, the `content.xml` of a formula object. The package, the manifest, frames, sizes and styles belong to the document writer, as relationships and images do for OMML.
7. **Equation numbers belong to the document.** `\tag` is not part of the formula. A single tag is returned to the writer; the tags of several lines are dropped with a warning.
8. **No markup from the source.** Elements and attributes come only from a closed vocabulary of the exporter; the formula's text, the StarMath and the TeX appear only as escaped character data, and characters XML cannot hold are dropped. Links need an explicit option and are returned as a target for the writer's `draw:a`.

## Verification

- `Tools/Coverage/odf.sh` exports the whole corpus. Every output must be valid against the W3C MathML 3 RELAX NG schema (pinned by commit and SHA-256) and stay within the exporter's vocabulary, with exactly the two annotations. The outputs of the corpus fixtures, embedded as formula objects in one flat text document, must be valid against the ODF 1.4 schema (pinned by SHA-256).
- The same script lets LibreOffice (`soffice --headless`, package `libreoffice-math` in CI) read every StarMath annotation, alone in a `math` element, and compares the characters LibreOffice reads with the characters of the MathML. A StarMath error makes LibreOffice drop or change characters, so this catches what LibreOffice users would see. It reads the whole corpus, so every pull request runs it.
- `Docs/Coverage/ledger-odf.json` records, per corpus surface, documentation example, fixture and KaTeX test, whether its inputs are exact or approximate; `Docs/Coverage/golden/odf.txt` holds a hash of every output.
- `Tests/Fixtures/ODF/mapping.json` holds the reviewed MathML and StarMath of single constructs, the cases of the OMML mapping fixture, checked by unit tests, with tests for strictness, links, tags, escaping and determinism.

At acceptance, all 41,406 accepted corpus inputs are valid MathML 3, LibreOffice reads all 41,218 non-empty StarMath annotations into the same characters, 35,403 outputs (85.5 %) are exact, and 1,181 of the 1,456 documentation examples.

## Consequences

- The ODF export is additive: a product, `Diagnostic.Component.odf` and the CLI format `odf`. It ships in the next minor release; nothing else in the public API changes.
- A change to the notation tree now also shows in the ODF golden corpus, and LibreOffice joins the Linux coverage job.
- The look in LibreOffice is checked by eye with a sample document before a release (first done on 2026-12-20 with the mapping fixtures in LibreOffice 24.2). Word opens ODF formulas through its own MathML import, which CI does not check.
