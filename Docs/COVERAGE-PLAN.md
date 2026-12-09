# Plan: full KaTeX 0.19.1 coverage (2026-12-09)

This plan lists what has to be built so that the public `latest` profile covers every command that KaTeX 0.19.1 registers. The counts come from the coverage run in [COVERAGE-0.1.0.md](COVERAGE-0.1.0.md), recomputed after `latest` began to try every internal route. The per-item data is in [Coverage/coverage-current.json](Coverage/coverage-current.json).

## What 100 % means

A KaTeX surface counts as covered when an input that KaTeX 0.19.1 accepts and that uses the surface passes these steps:

1. **Source:** `latest` accepts the input.
2. **MathML:** `latest` exports Presentation MathML for it.
3. **Native:** `latest` draws it as PDF with the KaTeX fonts and with OpenType. This step is not measured yet; see F1.
4. **Visual:** the output matches KaTeX within a stated tolerance. This step comes after 1.0 at the earliest, because no calibrated comparison exists.

The target for 1.0 is steps 1 to 3 for all 2,918 command surfaces and all 1,245 accepted documentation examples. The 14 settings (`trust`, `macros`, `leqno`, …) count as API options, covered by F3. The 16 surfaces for which no probe could be built are reviewed by hand in F0.

## Where we stand

| | Covered by `latest` | Missing |
| --- | ---: | ---: |
| Command surfaces | 1,874 of 2,918 (64 %) | 1,044 |
| KaTeX documentation examples | 815 of 1,245 (65 %) | 430 |
| Fixture catalogue | 186 of 217 (86 %) | 31 |

Every internal route now feeds `latest`, so no gap is left that only internal selections could close. All 1,044 missing surfaces need new engine work.

## Foundations

These come first, because every work package depends on them.

### F0: coverage as a CI gate

- Run `Tools/Coverage` in CI on every pull request. Compare against a committed ledger (`Docs/Coverage/coverage-current.json`). Fail if a covered surface regresses. Update the ledger in the same pull request when coverage grows.
- Vendor the pinned KaTeX 0.19.1 distribution and the census inputs (`SURFACES.jsonl.gz`, `DOCUMENTED_FORMS.jsonl.gz`) into this repository, so that the run no longer needs the donor checkout.
- Replace generated probes with hand-checked probes where a generic probe cannot isolate a surface, including the 16 without any probe.

### F1: native coverage on macOS

The same inputs through `HeadlessEngine` for PDF with both backends, as a macOS CI job. Coverage then has a native column. Earlier evidence suggests the native gap is larger than the MathML gap for OpenType: the donor audit saw 95 OpenType layout failures on the standard route. Many of those now reach the newer structural OpenType profile through the shared routes, but that is not measured.

### F2: one evolving grammar instead of new frozen versions

Today every extension is a new frozen selection (`sharedV1`–`V15`, text V1–V4) with its own digest-pinned registry. Adding the remaining 1,044 surfaces that way would produce dozens more versions, and `latest` would try them all in turn.

Instead:
- Keep **one** `latest` grammar and one registry that change from release to release. Each release pins its registry digest, so a release stays reproducible.
- The existing versions stay frozen and package-internal, as regression oracles for their tests.
- Over time, fold the standard, shared and text routes into the one grammar. When one route covers everything, `latest` stops trying routes in turn, and a rejection costs one compile instead of up to 27.

This is the main architectural decision in this plan. Without it, every work package below costs more.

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

## Work packages

Each package lists the surfaces it closes, what has to be built, and a rough size: S is days, M is one to two weeks, L is several weeks. Sizes assume F2 is in place.

| Package | Surfaces | What to build | Size |
| ---: | ---: | --- | :---: |
| **WP1** MathML export policy | 5 (+8 docs, 13 fixtures) | Negative spaces `\!`, `\negthinspace`, `\negmedspace` and `\negthickspace` as `mspace` with negative width. Row distances `\\[…]` together with `\hline` or `\|` rules in the structural presentation policy. | S |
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
| **WP4k** Generalized fractions | 4 | The internal `\\atopfrac`, `\\bracefrac`, `\\brackfrac` and `\\abovefrac`, which `\atop`, `\brace`, `\brack` and `\above` expand to. | S |
| **WP5** Text-mode symbols | 645 | Inside `\text{…}`: 540 mathematical alphanumeric characters, 45 text commands (`\S`, `\P`, `\dag`, `\ss`, `\ae`, `\o`, `\i`, `\j`, `\textless`, `\textbackslash`, `\textdegree`, quotes and dashes), accented Latin, `¥`, `°` and more. One text symbol table from KaTeX's `symbols.ts`, plus native font coverage for characters the KaTeX fonts lack (KaTeX falls back to system fonts). | M |
| | **1,044** | | |

## Order and milestones

| Release | Content | Expected surfaces |
| --- | --- | ---: |
| 0.2 | F0, F1, F2 decision and skeleton, WP1, WP2, WP4e, WP4i, WP4k | about 1,930 (66 %) |
| 0.3 | WP3, WP4a, WP4g | about 2,140 (73 %) |
| 0.4 | WP5, WP4b | about 2,840 (97 %) |
| 0.5 | WP4c, WP4d, F3, WP4j | about 2,880 (99 %) |
| 0.6 | WP4f, WP4h | 2,918 (100 %) |
| 1.0 | Native coverage at 100 % (F1), API review, release qualification | |

The order puts the most-used commands early. The factorial `!`, the dots, `\iff` and `\implies`, `\pmod`, `\overset` and `\underset`, and colour reach most documents. The largest single block, text symbols, comes after that, because it is broad rather than deep. Extensible arrows and equation numbering come last, because they need the most layout work.

## Risks

- **Native fonts.** KaTeX's fonts do not contain every text character. KaTeX relies on the browser's fallback fonts there. A native renderer needs an explicit fallback rule; the current resource model pins every font, so this is a design question for WP5.
- **Frozen evidence.** Many tests compare against digest-pinned outputs of the historical selections. F2 keeps those selections, so the tests keep their oracle. But new behaviour on `latest` needs its own tests, not edits to frozen evidence.
- **Measuring with probes.** A generated probe shows that one form of a command works, not every form. The documentation examples and hand-written probes in F0 reduce this risk. Visual quality is outside this plan.
