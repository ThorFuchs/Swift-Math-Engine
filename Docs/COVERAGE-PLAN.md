# Plan: full KaTeX 0.19.1 coverage (2026-12-09)

This plan lists what has to be built so that the public `latest` profile covers every command that KaTeX 0.19.1 registers. The counts come from the coverage gate in [Tools/Coverage](../Tools/Coverage/README.md), which CI runs on every push. The per-item status is in the ledger, [Coverage/ledger.json](Coverage/ledger.json).

## What 100 % means

A KaTeX surface counts as covered when an input that KaTeX 0.19.1 accepts and that uses the surface passes these steps:

1. **Source:** `latest` accepts the input.
2. **MathML:** `latest` exports Presentation MathML for it.
3. **Native:** `latest` draws it as PDF with the KaTeX fonts and with OpenType. Measured on macOS since F1, with one ledger per backend.
4. **Visual:** the output matches KaTeX within a stated tolerance. This step comes after 1.0 at the earliest, because no calibrated comparison exists.

The target for 1.0 is steps 1 to 3 for all 2,934 command surfaces and all 1,456 accepted documentation examples. The census has 2,949 surfaces. The 14 settings (`trust`, `macros`, `leqno`, …) count as API options, covered by F3, and `\]` is excluded because KaTeX rejects every input that uses it.

## Where we stand

| | Covered by `latest` | Missing |
| --- | ---: | ---: |
| Command surfaces | 2,934 of 2,934 (100 %) | 0 |
| KaTeX documentation examples | 1,458 of 1,458 (100 %) | 0 |
| Fixture catalogue | 217 of 217 (100 %) | 0 |
| Chemistry: `\ce` and `\pu` | 204 of 204 (100 %) | 0 |

Every surface, documentation example, fixture and chemical formula exports as MathML.

Natively, as PDF on macOS ([KaTeX fonts](Coverage/ledger-native-katex-fonts.json), [OpenType with STIX Two](Coverage/ledger-native-opentype.json), [IBM Plex](Coverage/ledger-native-ibm-plex.json)):

| | KaTeX fonts | OpenType (STIX Two) | IBM Plex |
| --- | ---: | ---: | ---: |
| Command surfaces | 2,934 (100 %) | 2,934 (100 %) | 2,934 (100 %) |
| KaTeX documentation examples | 1,458 (100 %) | 1,458 (100 %) | 1,458 (100 %) |
| Fixture catalogue | 217 (100 %) | 217 (100 %) | 217 (100 %) |
| Chemistry: `\ce` and `\pu` | 204 (100 %) | 204 (100 %) | 204 (100 %) |

Every input that exports as MathML also draws natively in all three fonts. `\H` in math on OpenType and IBM Plex uses the combining double acute (U+030B) from the math font's own cmap, the first accent of the living grammar beyond the frozen W25/W26 accent envelope (`OpenTypeLatestAccents`).

Where KaTeX leaves a character to the browser's fonts because no KaTeX font has it (⊶ ⊷ for `\origof` and `\imageof`, Þ þ, ☺ from `\char"263a`), the KaTeX-font backend draws it from one fixed fallback face, STIX Two Math, pinned to its binary hash. A wide accent over a body wider than every variant takes the largest variant centred over it, as the TeX engines, Firefox and MathJax do.

### Progress

| Date | Step | Surfaces | Docs | Fixtures |
| --- | --- | ---: | ---: | ---: |
| 2026-12-09 | 0.1.0: standard and newest shared grammar | 1,838 of 2,918 | 801 | 180 |
| 2026-12-09 | All internal routes in `latest` | 1,874 of 2,918 | 815 | 186 |
| 2026-12-09 | F0: new corpus with token-checked and hand-written probes | 1,886 of 2,934 | 815 | 186 |
| 2026-12-09 | WP1: negative spaces, row distances in every table, double rules | 1,891 of 2,934 | 823 | 199 |
| 2026-12-09 | F1: native measurement, KaTeX fonts | 1,861 of 2,934 | 802 | 199 |
| 2026-12-09 | F1: native measurement, OpenType | 1,852 of 2,934 | 784 | 151 |
| 2026-12-10 | WP6: native, KaTeX fonts (ordinary delimiters) | 1,881 of 2,934 | 814 | 199 |
| 2026-12-10 | WP6: native, OpenType (structural fallback) | 1,889 of 2,934 | 806 | 191 |
| 2026-12-10 | Native OpenType: `\textsf`/`\texttt` in IBM Plex Sans/Mono | 1,891 of 2,934 | 810 | 191 |
| 2026-12-10 | Native IBM Plex profile (Plex Math, Serif, Sans, Mono) | 1,891 of 2,934 | 804 | 190 |
| 2026-12-10 | Native OpenType and IBM Plex: short assembly joints overlap by their connector length | 1,891 of 2,934 | 819 | 193 |
| 2026-12-10 | Corpus: every example on KaTeX's two documentation pages (MathML) | 1,891 of 2,934 | 924 of 1,456 | 199 |
| 2026-12-10 | The same corpus natively: KaTeX fonts / STIX Two / IBM Plex | 1,881 / 1,891 / 1,891 | 915 / 912 / 912 | 199 / 193 / 193 |
| 2026-12-11 | Builtin macros, text symbols, TeX primitives, primes, line breaks, equation numbering and `\tag` (MathML) | 2,914 of 2,934 | 1,434 of 1,456 | 217 |
| 2026-12-11 | The same natively: KaTeX fonts / STIX Two / IBM Plex | 2,892 / 2,911 / 2,911 | 1,421 / 1,429 / 1,429 | 217 / 212 / 212 |
| 2026-12-11 | HTML extensions, `\verb`, `\H` in math, reflectbox and `\mapsfrom`, no-break space, struts, clamped advance (MathML) | 2,927 of 2,934 | 1,453 of 1,456 | 217 |
| 2026-12-11 | The same natively: KaTeX fonts / STIX Two / IBM Plex | 2,910 / 2,927 / 2,927 | 1,445 / 1,452 / 1,452 | 217 / 212 / 212 |
| 2026-12-11 | Commutative diagrams (`{CD}`), x-arrow label padding in the label's em (MathML) | 2,934 of 2,934 | 1,456 of 1,456 | 217 |
| 2026-12-11 | The same natively: KaTeX fonts / STIX Two / IBM Plex | 2,917 / 2,934 / 2,934 | 1,448 / 1,455 / 1,455 | 217 / 212 / 212 |
| 2026-12-11 | Native: KaTeX-font text accents, STIX Two fallback for glyphs the KaTeX fonts lack, wide accents over long bodies on OpenType: KaTeX fonts / STIX Two / IBM Plex | 2,934 / 2,934 / 2,934 | 1,456 / 1,455 / 1,455 | 217 / 217 / 217 |
| 2026-12-11 | Native: `\H` in math on OpenType and IBM Plex: KaTeX fonts / STIX Two / IBM Plex | 2,934 / 2,934 / 2,934 | 1,456 / 1,456 / 1,456 | 217 / 217 / 217 |

The F0 corpus changed the denominator: it probes every surface except the settings and `\]`, and it keeps every generated probe that KaTeX accepts instead of the first three. That found 13 text accents (`\'`, `\"`, `\v`, …) and `\textcircled` that worked only in their text-mode form, and showed that `\atop`, `\brace`, `\brack` and `\above` already work (WP4k). It also removed false positives: a probe such as `\\cdrightarrowx` contains the spelling `\\cdrightarrow` but is a row break followed by text.

On 2026-12-10 the corpus was checked against katex.org. KaTeX 0.19.1 is the latest release, and the two documentation pages on KaTeX's `main` branch (`supported.md`, `support_table.md`) are byte-identical to those at tag `v0.19.1`. Every command and environment that they list as supported is a census surface and has a probe in the corpus. The exceptions were `\ce` and `\pu`, which belong to KaTeX's mhchem extension (covered since 2026-12-27, see below), and the delimiters `\(`, `\)`, `\[`, `\]` of auto-render. However, the documentation examples came only from the 1,476 rows of the census's `DOCUMENTED_FORMS`, which leave out many examples on those pages. Both pages are now pinned in [ThirdParty/KaTeX-0.19.1/Docs](../ThirdParty/KaTeX-0.19.1/Docs/README.md), and `build_corpus.py` adds every example on them that KaTeX accepts: 211 more inputs. Among the 110 of them that `latest` does not yet cover are the numbered environments (`equation`, `align`, `gather`, `alignat`, WP4h), `\tag`, `CD`, the colon relations (`\coloneq`, `\Colonsim`, …), `\rule`, `\kern`, `\colorbox`, `\Set` and `\braket`, and the Unicode alphabets inside `\text`. Natively, the KaTeX fonts draw 915 of the 1,456 examples, STIX Two and IBM Plex 912 each.

On 2026-12-27 KaTeX's mhchem extension joined. `Sources/SwiftMathTeX/Mhchem*.swift` is a port of its `mhchem.js`, which turns the argument of `\ce` or `\pu` into the TeX that draws it; the expansion stage calls it like a builtin macro. `MhchemTests` compares the port with `mhchem.js` string by string on 1,712 arguments ([Tools/Chemistry](../Tools/Chemistry/README.md)). The corpus loads the extension into KaTeX, so that it also has the two documentation examples that use it, and 204 more formulas. One difference is on purpose: when a macro's argument stands inside `\ce`, KaTeX compares positions in two different texts and can add a space, so that it reads `\newcommand{\x}[1]{\ce{Na#1}}\x{+}` as an addition. The engine reads it as `\ce{Na+}`.

## Foundations

These come first, because every work package depends on them.

### F0: coverage as a CI gate (done)

- CI runs `Tools/Coverage/run.sh` on every push, against the public `MathMLEngine`. It compares the result with the committed ledger `Docs/Coverage/ledger.json` and fails on any regression, and also on any gain that the ledger does not record.
- The census (`SURFACES.jsonl.gz`, `DOCUMENTED_FORMS.jsonl.gz`) is vendored in `Tools/Coverage/Census`. KaTeX 0.19.1 was already pinned in `ThirdParty`. The corpus of KaTeX-accepted inputs is committed, so the gate needs no node; only regenerating the corpus does.
- A generated probe counts only if it contains the surface's spelling as a token. Surfaces that no generated probe can isolate have hand-written probes in `Tools/Coverage/hand_probes.json`, each checked against KaTeX.
- The gate showed that every render rebuilt the registry and the compiler's font-recipe index. Both are now built once per process, which makes `MathMLEngine.render` about 50 times faster for short formulas. The full run takes about two minutes on four cores.

### F1: native coverage on macOS (done)

- A macOS CI job renders the same corpus through the public `FormulaRenderer` as PDF, once with the KaTeX fonts and once with OpenType (`Tools/Coverage/native.py`). Each backend has its own ledger and the same rules as the MathML gate. The corpus runs in shards; an input that crashes or hangs the renderer is isolated and reported. The first run had no crash.
- The gaps it found are listed under "Where we stand". They form a new package, WP6.
- The first run took 48 minutes for 40,000 inputs, about 110 ms per render. Every render rebuilt its font owners: it read and hashed the font files, decoded the STIX MATH table, measured hundreds of glyphs with CoreText and recomputed the registry selections. All of that depends only on the pinned bytes and the registry, so it is now done once per process. Owners stay per request and bound to their creating thread. `native.py --profile` times the owners and a few whole renders; CI prints it before the gate.

### F2: one evolving grammar instead of new frozen versions

Today every extension is a new frozen selection (`sharedV1`–`V15`, text V1–V4) with its own digest-pinned registry. Adding the remaining 1,044 surfaces that way would produce dozens more versions, and `latest` would try them all in turn.

Decision: [ADR 0001](ADR-0001-ONE-GRAMMAR.md). There is one grammar, `latest`, and one registry. Both change with the package version (SemVer), not as named selections. Profiles exist only for output and backend: MathML, and native with the KaTeX fonts, OpenType or IBM Plex. A golden corpus of MathML and native hashes replaces the frozen selections as the regression oracle. Once it guards every change, the frozen selections are folded into `latest` and deleted:

1. Golden corpus, gated in CI.
2. Remove the `latest` routes that win no input.
3. Fold the text routes, the structural and brace-label OpenType layouts, and the KaTeX-font sharedV14 gap into `latest`.
4. Delete the frozen selections and the tests that pin them.

This is the main architectural decision in this plan. Without it, every work package below costs more.

Status (2026-12-10): `MacroSelection.latest` (producer `SM.TeX.macro.latest`, notation schema 36) existed until phase A folded it into the standard compiler; the paragraphs below record the steps. It accepts what sharedV15 accepts and replaces sharedV15 at the head of the `latest` routes in both engines. On the corpus, `latest` and sharedV15 accept and export the same inputs, and the MathML and native ledgers did not change. The planned second registry next to W24 is dropped: the W24 registry becomes the one registry and grows.

Step 1 is done: [Docs/Coverage/golden](Coverage/golden) holds the output hashes for MathML and the three native backends, and CI checks them on every push. Step 2 is done. MathML tries only `latest` and the V4 text grammar after the standard grammar. The native engine tries the standard grammar, `latest`, and one text route: V3 on the KaTeX fonts (V4 has no KaTeX-font layout), the V4 composition elsewhere. The native gate counts which route draws each input: on 6ca6ad8 the standard grammar drew about 21,000 inputs per backend, `latest` 994, text 110 (V3, KaTeX fonts) or 142 (V4), and sharedV14 and the other text routes none. Removing the other 21 macro routes and text V1–V3 (V3 except on the KaTeX fonts) left every golden file unchanged.

Step 4 has started, ahead of step 3, because the frozen selections block every other change. Its first part is done: `MacroSelection` has the single case `latest`, and the native `HeadlessInput` has only `latest`, `math`, `macroLatest` and the text routes. The per-version branches in the layout and export code that chose between selections are gone. Tests that pinned a frozen version were removed (the replay batches, the V4 reference corpus, the alternate-selection audit, and the latest-versus-sharedV15 equivalence test, which the golden corpus replaces). Tests that check behaviour now run on `latest`. Some rejection tests turned out to pin frozen gaps that KaTeX 0.19.1 does not have, such as `\sqrt[3]{x}`, `\frac12` and `\newcommand{\f}[10]`; they were dropped. The second part removed the producer and schema constants per version, the compiler chains that compared them and the macro layout profiles per version. The third part deleted the historical source registries e05–e23 (about 19 MB) and the E18, E19 and E21 native admissions. A trace of the MathML coverage run and of the portable layout probe showed that neither opens any of them; only tests loaded them, and those tests were removed with them. The fourth part removed the fifteen macro parser switches, which the compiler always turned on, and the shared text V7–V11 shaping paths, which had no callers. The fifth part retired the RC1 fixture archives (8 MB) and their restore chain in `Scripts/CI/test.sh`. A trace of the test suite showed that only three restored files were still read by tests that check live code: the E17 consumer card and the E19 unit vectors now sit in `Tests/Fixtures/Admission`, and the digest stream tests use a generated stream instead of the 132 MB K201 corpus. The tests that only re-checked historical corpora, saved display lists or the E10 candidate registries were removed. The sixth part collapsed `KaTeXPreparationContext` to its one live case, `w24EverydaySource`. The 15 feature predicates were all constant for it, so the layout code now takes the W24 path unconditionally, and the per-context preparation gaps, face sets and revisions are gone. A dump of the context's faces, prepared scalars, profiles, schema and admitted tuples was identical before and after. The macOS tests that prepared retired contexts (Greek, symbols, tables, authoring, the feature stages, W23) were removed. The provider lifecycle tests now use the W24 owner. The seventh part folded the TeX compiler's retired registry branches. The compiler now admits only the W24 everyday registry or an ordinary registry without an atom contract; the table, authoring, feature, convergence, raw-data and compatibility contexts are gone with the parser paths they switched on, including the ignored display breaks inside `equation*` and the raw-data lexer mode. The eighth part did the same for the MathML exporter: its fourteen support flags for retired selections collapsed into the W24 check, the `convergenceW19` core target is gone, notation carrying raw-data metadata is rejected instead of exported, and the unreferenced revision constants of the compiler, exporter and layout engine are removed. The ninth part removed the empty-fraction validation entries for the convergence and W23 registries with their recursive proof, which only a test that expected them to throw still called, and 61 test files that had kept only helpers and imports after the earlier pruning; three compiled host-guide examples stay on purpose. The tenth part removed the `\htmlData` raw-data pilot of the retired W23 raw-data registry: its model types and notation field, the raw-argument lexer, the registry declaration and the two source and layout profiles. KaTeX's `\htmlData` stays outside the grammar until the living grammar adds it. The eleventh part reduced the model's fraction and display provenance checks to the W23 and W24 selections, removed the E18 display and stretch identities and the E19 convergence identity, and deleted the ignored display break record, which the compiler stopped producing in the seventh part; `TableIntent` now uses synthesized coding with the same keys. The twelfth part swept unreferenced package declarations: a scan for package-level names that occur only at their own declaration found 56, among them the registry identities of the retired selections, the old revision constants, the lab report types, two unused plain-text OpenType layout routes and 15 layout profile cases. Stored properties of decoded records were kept. The thirteenth part reduced the OpenType layout profiles to the four live ones: `openTypeW24` for the everyday path and `openTypeW25V5`, `openTypeRC1BraceLabelsV1` and `openTypeMacroSharedV15` for the structural path. The O1, O2, O3, W23 and W25–W25V4 profiles are gone with their projectors, the W23 spacing branch of the row layout, the construction and common inventories of the prepared metrics and the provider's O1 and O3 preparation. A projection now names its profile explicitly. Tests that only checked a retired profile were removed; tests whose behaviour still holds now run on the structural profile, and mixed-context checks use W24 as the second live profile. The fourteenth part removed the O1, O3 and W23 OpenType resource selections with their four manifest and map files. A semantic atom or delimiter now always names its logical map, which must be the W24 or the W26 dotless map, and the decoder tests read the STIX bytes through the W24 selection. A qualified scan of the contract enums removed their unreferenced producer, policy and revision constants and the `OpenTypeW26Contract` alias. The fifteenth part removed the W23 source contract with its registry checks and the W23 branches of the fraction and display provenance checks; W24 keeps the KaTeX commit, source profile and font recipe selection it shared. The MathML exporter's presentation policies collapsed to the one live W26 presentation (the released W24, W25 and text-style V2 policies had no caller outside tests; the M13 and M25 contract tests now check the W26 output), and `TeXCompiler` and `CoreExporter` lost their `firstSlice` default initializers. The sixteenth part folded the resource manifest chain behind the OpenType faces. Each face had five resource identities (W24, W25, accents, decorations, dotless), each with its own manifest, and three logical maps; loading the dotless selection hash-checked the whole chain, but no manifest was ever read for its content. Each face now has one identity and one manifest (`LAYOUT-MANIFEST.json`, `IBMPLEXMATH-LAYOUT-MANIFEST.json`) naming its font, the logical map both faces share (`LOGICAL-MAP.json`) and its two role files (`ACCENT-ROLES.json`, `DECORATION-ROLES.json`, with the face prefix for Plex). The role files and the logical map keep their bytes, so the role inventories and the semantic map identity are unchanged; the manifests are new and carry no predecessor. `Tools/OpenTypeRoles/generate_manifests.py` derives the Plex manifest from the STIX one. Semantic atoms and delimiters now admit only the one logical map, and the unused STIX math-text closure is gone. Step 4 is complete.

Step 4 is followed by the merge of the three source grammars into one (ADR 0001, phase A). Macro expansion is now a pre-stage of parsing: `TeXExpansionStage` runs definitions and expands authored macros, `\TextOrMath`, `\@firstoftwo`, `\@secondoftwo`, `\expandafter` and `\cdots` in one pass, and the one parser reads the expanded tokens. Each token keeps its source range; a generated token takes the range of the argument token it copies or of the invocation that produced it. Inside text only authored macros expand, and the arguments of `\url` and `\href` stay raw. The standard grammar now builds text, and the MathML exporter writes text nodes on the ordinary route, so `MathMLEngine` has a single route. On the corpus this accepts 22,260 inputs where the three-route cascade accepted 22,134, and loses none. Markup and stylesheet are identical for every input the cascade accepted, apart from provenance attributes: the 1,116 inputs that only the macro route used to render now carry the origin of the one grammar, and text that only the inline text route rendered is now accepted in display mode too. The native `FormulaRenderer` now uses the same single route: `HeadlessInput` has only `latest` and `math`, and the shared execution and presentation export entry points are gone. On the native gate this accepted 107 more inputs on the KaTeX fonts and 182 more on each OpenType face; one input was lost, `\text{\textcircled a}`, which a later commit restored on the OpenType faces (the KaTeX fonts still lack it), and `\text{\(\frac a b\)}` renders differently on OpenType. Then the parallel machinery went: the macro compiler entry with its authority types, the macro parser pilot (macro cursor, parallel parse frames and trace validation), the text compile and export entry points, the text source profiles `katex0191TextV1`–`V4`, the macro schema and producer tuple with `MacroSelection` and `MacroCompilationContract`, and the generated-relation authority that the one grammar never grants. The KaTeX layout's text, accent, Unicode and macro switches are one `sharedText` switch, and the shared layout profiles are named `kaTeXSharedText` and `openTypeSharedText` (their recorded identities are unchanged). The removal steps kept the MathML golden corpus and the ledgers unchanged, apart from the recorded native changes above. 

Phase B is done: each backend has one layout. On OpenType (STIX Two and IBM Plex), `FormulaRenderer` used to try four layouts in turn: the W24 everyday layout, the structural W25 layout, the brace-label layout and the shared layout. The text layout was a fifth path. A measurement of every corpus input on Linux showed:
- The shared layout draws every formula that any of the four draws (33,134 inputs on STIX Two, 33,142 on IBM Plex).
- It draws exactly what the winning layout drew, except for 193 inputs per face, all fractions (`\frac`, `\dfrac`, `\cfrac`) that the W24 layout drew. The W24 layout left out the null delimiter space of 0.12 em that KaTeX puts on both sides of a fraction. The shared layout keeps it, so these 193 goldens per face changed on purpose.
- The text layout gives the same display list as the shared math layout for every formula without text.

So OpenType now runs one layout, the shared one. The text faces are opened only when a formula has text; without text the same layout draws with the math face alone. This keeps supplied fonts working with the math face alone. On the KaTeX fonts, the text-capable layout gives the same display list as the plain one for all 33,142 formulas without text, so it now draws every formula, and the KaTeX-font goldens did not change. The OpenType math selections (`HeadlessOpenTypeMathSelection`) and the internal source routes (`HeadlessInput`) are gone, and `FormulaRenderer.render` is one compile and one layout. `LayoutProbe`, which rebuilt the old routes from dumped Core Text measurements, is replaced by the FreeType probe, which runs the real engine on Linux.

### KaTeX parity

`Tools/Parity` measures one covered example per surface, documentation example and fixture (4,607 samples) with KaTeX 0.19.1 itself, through Swift-KaTeX, and with the KaTeX-font backend: height and depth from the struts of KaTeX's HTML, the width of inline formulas from its WebKit layout. CI on macOS gates the result against `Docs/Coverage/parity-katex-fonts.json`. The first run: 4,174 samples match within 0.01 em (91.7 % of the measured ones), 380 differ, and 53 are empty formulas without a strut (comments, definitions, `\nonumber`). The median difference is 0.0002 em in width and 0 in height and depth. The differences cluster in text-mode symbols (187), math symbols (60), line breaks in inline formulas, `CD` diagrams, and arrays with `\arraystretch`.

The first fixes: `\arraystretch` from a definition or the macros option, as KaTeX's parseArray reads it; `CD` diagrams centred with the empty row cd.ts ends every diagram with; inline lines flush left, without the outer column separation of an array. The probe now marks two cases KaTeX cannot measure. Formulas KaTeX breaks into lines are bases of their own, so they compare by width only. A difference is a fallback when the formula has a character without a glyph in the KaTeX fonts (`Tools/Parity/katex-font-coverage.txt`; the browser draws it in a fallback font, the mathematical alphanumerics among them) or one KaTeX has no metrics for. Now 4,190 samples match (97.5 % of the measured ones), 254 are fallbacks and 108 differ. The remaining clusters: ® (KaTeX draws a script-size R in `\textcircled`) and the `&` rows of `CD`; a few are the browser's one-pixel minimum width of rules and separators.

Then the font styles: under `\mathit` a symbol carries no italic correction (buildCommon.makeSymbol), and adjacent symbols of one font class merge into one node that keeps only the last italic correction (buildCommon.tryCombineChars), as in `\mathscr`, `\boldsymbol`, `\mathsf` and `\mathsfit`. Then `\mathop` of one symbol, the colons among them: op.ts centres it on the axis with CSS `top`, which moves the glyph and not the box, so its height and depth stay unshifted and only limits see the shift. Now 4,264 samples match (99.1 %) and 38 differ. Then the browser's own measures: in text `--` and `---` are en and em dashes (Parser.formLigatures, not in the typewriter font); the degree sign and the `\@not` slash take their glyph's advance, which KaTeX's metric table overstates; the .2em drop of `\textcircled` is a CSS `top` and leaves the box; and the null delimiters beside a fraction are .12em at the base size in every style. Now 4,284 samples match (99.6 %) and 19 differ. Then two extents: an `\hline` at the edge of an array adds its thickness (array.ts makes the rules vlist children), and the base of `\underset` and `\overset` sits in a span whose extent is never negative. Now 4,288 samples match (99.7 %) and 15 differ. Then two from the parser: adjacent symbols that combine (AMS symbols carry the class amsrm) are one atom before the bin cancellation, so a run of AMS binary operators is spaced as one; and the argument of `\fbox`, `\colorbox`, `\fcolorbox`, `\angl` and `\raisebox` is an hbox, text in `\textstyle`, so it keeps the text size in a script. Now 4,291 samples match (99.7 %) and 12 differ. Then text: buildCommon.makeSymbol gives no symbol in text mode an italic correction, which fixes the styled Unicode letters and the AMS symbols in text (140 more samples match). One fallback, `\text{𝑇}`, matched by chance before and no longer does: the KaTeX fonts have no glyph for it. Now 4,430 samples match (99.8 %) and 10 differ.

### F3: render options

KaTeX's settings become one `RenderOptions` value that both public entry points accept:
- `trust` (needed by WP4j)
- `macros`: user macros, persistent across calls if the caller wants
- `throwOnError` and `errorColor`
- `strict`
- `maxExpand` and `maxSize`
- `leqno` and `fleqn` (needed by WP4h)
- `minRuleThickness`
- `colorIsTextColor`
- `globalGroup`

`displayMode` and `output` already exist as `mode` and the choice of entry point.

Status: every option but `strict` is in `RenderOptions`. `maxExpand` counts authored and option macro expansions together, with KaTeX's message when it is exceeded; nil lifts KaTeX's limit, and the budgets' `expansionSteps` still stops a runaway formula. With `globalGroup`, definitions outside any group are global. Each result carries `macros`, the caller's macros with the formula's global definitions, which stands in for KaTeX's shared, mutated macros object. `strict` is not offered: the engine renders what KaTeX renders with its default `strict: "warn"` and reports no LaTeX-compatibility warnings.

## Work packages

Each package lists the surfaces it closes, what has to be built, and a rough size: S is days, M is one to two weeks, L is several weeks. Sizes assume F2 is in place.

All work packages are done (see [Where we stand](#where-we-stand)). The table keeps the plan as written on 2026-12-09: the surface counts are what each package had open then.

| Package | Surfaces | What to build | Size |
| ---: | ---: | --- | :---: |
| **WP1** MathML export policy | **done:** 5 (+8 docs, 13 fixtures) | Negative spaces `\!`, `\negthinspace`, `\negmedspace` and `\negthickspace` as an empty `mspace` with a negative inline-start margin, because MathML Core has no negative width. Row distances `\\[…]` in every table environment, with KaTeX's row model (`\arraystretch` of the environment, `\jot` only in the alignment environments). Two solid rules on one boundary (`\hline\hline`, `\|\|`) as a CSS double border. Mixed or triple rules on one boundary are still refused. | S |
| **WP2** Math symbols and controls | 23 | `!` and `?` as math symbols (factorial), control space `\ `, `\space`, `\nobreakspace`, `\nobreak`, `\allowbreak`, `\origof`, `\imageof`, `Ð`, `Þ`, `þ`, the box-drawing corners. Mostly registry rows plus a font check. | S |
| **WP3** KaTeX macro library | 180 | Port KaTeX's `macros.ts` definitions as expansion into existing primitives: `\iff`, `\implies`, `\impliedby`, the `\dots` family, `\vdots`, `\pmod`, `\bmod`, `\pod`, `\mod`, the colon family (37), negated relations (`\ngeqq`, …), aliases (`\N`, `\R`, `\Z`, `\darr`, `\lang`, …, about 50), `\TeX`, `\LaTeX`, `\KaTeX`, bra-ket and sets, `\not`, `\underbar`, `\dddot`, `\ddddot`, `\newline`, and Unicode relations (`≘`, `≙`, …). The expansion machinery already exists in the shared routes; the work is the definitions and the primitives a few of them still need. | M |
| **WP4a** Atom classes and stacking | 12 | `\mathord`, `\mathbin`, `\mathrel`, `\mathopen`, `\mathclose`, `\mathpunct`, `\mathinner`, `\@binrel`; `\overset`, `\underset`, `\stackrel`; `\pmb`. Notation nodes exist for classes and scripts; the work is the frontend, then MathML and layout. | M |
| **WP4b** Colour | 58 | `\color`, `\textcolor` and the 56 named colours. Needs colour in the notation model, MathML (`mathcolor`) and the native renderer. | M |
| **WP4c** Boxes and cancels | 11 | `\boxed`, `\fbox`, `\colorbox`, `\fcolorbox`, `\cancel`, `\bcancel`, `\xcancel`, `\sout`, `\phase`, `\angl`, `\angln`. New layout nodes (frames, strikes), MathML `menclose`. Depends on WP4b for colour boxes. | M |
| **WP4d** Spacing, phantoms, positioning | 25 | `\kern`, `\mkern`, `\hskip`, `\mskip`, `\hspace`, the `\phantom` family, `\smash`, the lap family, `\raisebox`, `\vcenter`, `\mathstrut`, `\rule`, `\hbox`, `\reflectbox`. Dimension parsing with units, plus layout boxes with overridden metrics. | M |
| **WP4e** Sizes and old font switches | 17 | `\tiny` … `\Huge`, `\rm`, `\sf`, `\tt`, `\bf`, `\it`, `\cal`. Switches that apply to the rest of the group; sizes scale layout. | S |
| **WP4f** Extensible arrows and CD | 29 | 22 `\x…` arrows with over and under labels, stretchy arrow construction in both font backends, and the `CD` environment with its arrows. | L |
| **WP4g** Definitions and expansion primitives | 14 | `\newcommand`, `\renewcommand`, `\providecommand`, `\let`, `\futurelet`, `\global` forms, `\noexpand`, `\@ifnextchar`, `\@ifstar`, `\relax`, `\message`, `\errmessage`, `\show`. Builds on the existing `\def` support. | M |
| **WP4h** Equation numbering | 10 | `\tag`, `\notag`, `\nonumber` and the environments `align`, `alignat`, `gather`, `gathered`, `equation`. Display-only layout with tags, `leqno` and `fleqn` (F3). | L |
| **WP4i** `\verb` and `\mathchoice` | 4 | `\verb` (also fixes the lexer difference the donor audit found), `\mathchoice`, `\operatorname@`, and `\htmlData` key parsing. | S |
| **WP4j** Trust-gated commands | 7 | `\href`, `\url`, `\htmlClass`, `\htmlId`, `\htmlStyle`, `\includegraphics`. Only behind `trust` (F3). MathML gets attributes; native output ignores the HTML parts and draws the content. | M |
| **WP4k** Generalized fractions | **already covered:** 4 | The internal `\\atopfrac`, `\\bracefrac`, `\\brackfrac` and `\\abovefrac`, which `\atop`, `\brace`, `\brack` and `\above` expand to. The 0.1.0 probes could not reach them; the hand-written probes in F0 show they work. | – |
| **WP5** Text-mode symbols | 645 | Inside `\text{…}`: 540 mathematical alphanumeric characters, 45 text commands (`\S`, `\P`, `\dag`, `\ss`, `\ae`, `\o`, `\i`, `\j`, `\textless`, `\textbackslash`, `\textdegree`, quotes and dashes), accented Latin, `¥`, `°` and more. One text symbol table from KaTeX's `symbols.ts`, plus native font coverage for characters the KaTeX fonts lack (KaTeX falls back to system fonts). | M |
| **WP6** Native parity | 0 (done) | Surfaces that export as MathML but do not draw natively (F1). Done: the ordinary delimiters with KaTeX fonts; the structural W26 layout on OpenType (generalized fractions, matrix and display environments, `cases` variants, `subarray`, `\substack`, table rules, `\imath`, `\jmath`, wide decorations); `\textsf` and `\texttt` in IBM Plex Sans and Mono; the text accents `\^`, `\~`, `\c`, `\textcircled` with KaTeX fonts; the STIX Two fallback face for glyphs the KaTeX fonts lack; wide accents over long bodies; `\H` in math on OpenType and IBM Plex. | M |
| | **1,043 open on 2026-12-09, none open now** | | |

## Order and milestones

The intermediate releases 0.2 to 0.6 were not published: their content shipped together in 1.0.0-rc.1, with native coverage at 100 %, the API review and the release qualification.

| Release | Content | Expected surfaces |
| --- | --- | ---: |
| 0.2 | F0 (done), WP1 (done), WP4k (already covered), F1 (done), F2 (one grammar, golden corpus, consolidation), WP2, WP4e, WP4i | about 1,935 (66 %) |
| 0.3 | WP3, WP4a, WP4g | about 2,140 (73 %) |
| 0.4 | WP5, WP4b | about 2,840 (97 %) |
| 0.5 | WP4c, WP4d, F3, WP4j | about 2,880 (99 %) |
| 0.6 | WP4f, WP4h | 2,934 (100 %) |
| 1.0 | Native coverage at 100 % (F1), API review, release qualification | |

The order puts the most-used commands early. The factorial `!`, the dots, `\iff` and `\implies`, `\pmod`, `\overset` and `\underset`, and colour reach most documents. The largest single block, text symbols, comes after that, because it is broad rather than deep. Extensible arrows and equation numbering come last, because they need the most layout work.

## Risks

- **Native fonts.** KaTeX's fonts do not contain every text character. KaTeX relies on the browser's fallback fonts there. A native renderer needs an explicit fallback rule; the current resource model pins every font, so this is a design question for WP5.
- **Frozen evidence.** Many tests compare against digest-pinned outputs of the historical selections. F2 replaces that oracle with the golden corpus before it deletes the selections; tests that check behaviour rather than a version move to `latest`.
- **Lossy fallbacks.** Before WP1, `latest` covered arrays with row distances by falling back to a shared macro grammar, and that grammar printed `[2pt]` as text in the next cell. The gate counts what exports, not what is right. Any surface that `latest` covers only through a fallback route deserves a check of its output; F2 removes this class of error.
- **Measuring with probes.** A generated probe shows that one form of a command works, not every form. The documentation examples and hand-written probes in F0 reduce this risk. Visual quality is outside this plan.
