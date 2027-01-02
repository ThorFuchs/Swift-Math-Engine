# Changelog

This project uses [semantic versioning](https://semver.org). From 1.0.0 on, a change that breaks the public API needs a new major version.

## Unreleased

## 1.4.3 (2027-01-02)

Works next to Swift-Typography 0.4.

### Changed

- The requirement on Swift-Typography is `from: "0.3.2"` instead of `.upToNextMinor(from: "0.3.2")`. An app can use this package next to others that need Swift-Typography 0.4. The goldens are unchanged with 0.4.1.

### Compatibility

The public Swift API and the output are unchanged from 1.4.2. The CLI reports version 1.4.3.

### Repository

These changes are outside the package's products; its API and output are unchanged.

- SwiftMath Gallery fits iPhone and narrow iPad windows: a search shows its results, one menu holds font, comparison and size, and the playground's controls, an example's source and a demonstration's title no longer run out of room. Choosing a page during a search ends the search on every platform.
- On iPhone and in narrow iPad windows, a page keeps its title and toolbar, the inspector has a Done button, the first entry of the export and action menus works where it lies over another button, and pages fit the largest text sizes. The reason why a formula didn't draw wraps instead of running out of its card.
- SwiftMath Gallery's bundle ID is `de.thorfuchs.MathGallery`, the same as that of the app for iPhone and iPad. It was `org.swiftmath.gallery`.

## 1.4.2 (2026-12-28)

Arrows with a label in Word.

### Fixed

- Office Math: an arrow with a label above it, such as the one of `\ce{A ->[k] B}` or `\xrightarrow{k}`, stands on the line with its label above. In Word the label stood on the line and the arrow hung below it.

### Compatibility

The public Swift API is unchanged from 1.4.1. Only the Office Math output of arrows with a label above changes. The CLI reports version 1.4.2; the one built from 1.4.1 still says 1.4.0.

### Repository

These changes are outside the package's products; its API and output are unchanged.

- Gallery inspector: *Copy MathML* copies only the MathML of the formula shown. Right after a change it could copy the previous formula's, and for a formula with an error it copied an empty text; now the button is disabled then, and the inspector says that there is no MathML ([#28](https://github.com/ThorFuchs/Swift-Math-Engine/issues/28)).
- `Examples/SwiftMathGallery/Scripts/test_make_dmg.py` checks, with stand-ins for Apple's tools, that a Gallery image without a certificate, a notary key, an accepted submission or a passed Gatekeeper check is never attached to a release ([#29](https://github.com/ThorFuchs/Swift-Math-Engine/issues/29)).

## 1.4.1 (2026-12-28)

Arrows without a label in Word.

### Fixed

- Office Math: an arrow without a label above it, such as the one of `\ce{A -> B}` or `\xrightarrow{}`, is a long arrow character. It was a tiny arrow under a placeholder box in Word. An empty label below an arrow is left out for the same reason.

### Compatibility

The public Swift API is unchanged from 1.4.0. Only the Office Math output of arrows with an absent or empty label changes.

## 1.4.0 (2026-12-28)

Chemical formulas: the engine reads `\ce` and `\pu`.

### Added

- `\ce{…}` draws chemical formulas and reactions and `\pu{…}` numbers with their units, in the notation of mhchem: `\ce{SO4^2- + Ba^2+ -> BaSO4 v}`, `\ce{^{227}_{90}Th+}`, `\ce{A <=>[k1][k2] B}`, `\pu{123 kJ//mol}`. They are a Swift port of the mhchem extension of KaTeX 0.19.1 and always on, in every output, in macros and in the editor support. `\tripledash`, which the extension also defines, draws its dashed bond. A formula that defines `\ce` or `\pu` itself, or gets them from the `macros` option, keeps its own definition. Office Math, Typst and OpenDocument report an approximation where the format has no counterpart to an invisible box that mhchem uses to align a script.
- The bundled KaTeX reference has the documentation's two examples of them. `ReferenceCatalogue.chemistry` in `SwiftMathReference` is a second catalogue that explains the whole notation in 78 examples. `Example.explanation` and `ReferenceExample.explanation` hold the sentence on each.
- SwiftMath Gallery has a Chemistry page with these examples, and the documentation site shows them with their drawings. The article *Writing chemical formulas and quantities* in `SwiftMathML` summarises the notation.

### Fixed

- `\mathrm` also accepts `?`, `!`, brackets, braces and characters beyond ASCII that KaTeX reads as text, such as the micro sign in `\mathrm{µm}`.

### Compatibility

The public Swift API only gains the declarations above. Fonts and deployment targets are unchanged from 1.3.0, and so is the output of every formula that 1.3.0 accepts. `\ce` and `\pu` without a definition were errors before. The CLI reports version 1.4.0.

## 1.3.0 (2026-12-27)

`swift-math` describes itself to scripts and shells, and can be packed for people without Swift.

### Added

- `swift-math capabilities --json` describes the commands, options and exit statuses, and `swift-math completions bash|zsh|fish` writes completions for `swift-math` and `mtc`. Both read the table that also parses the command line and writes the help.
- `--diagnostics json` writes every message on standard error as one JSON object per line, with its code and span ([Docs/CLI.md](Docs/CLI.md)).
- `swift-math --version --json`, `swift-math help COMMAND`, `COMMAND --help`, `--option=value`, and `--` before a file name that starts with a hyphen.
- `Scripts/CLI/package_cli.py` packs `swift-math` with its fonts and licenses for people without Swift: for macOS on Apple silicon, and for Linux on x86_64 and arm64 as one static program that needs no system libraries ([Docs/CLI-PROGRAMS.md](Docs/CLI-PROGRAMS.md)). The workflow `CLI programs` builds the archives and installs them on fresh systems; it publishes nothing. A Homebrew package can install the command under the short name `mtc` as well.

### Changed

- `SwiftMathFreeType` also compiles with musl, as Swift's static Linux SDK needs it.
- `swift-math help` lists the commands; the options moved to `swift-math help check` and `swift-math help render`. Some messages about a wrong call read differently.

### Compatibility

The public Swift API, output, fonts and deployment targets are unchanged from 1.2.1, and so are the exit statuses of the CLI. The CLI reports version 1.3.0.

## 1.2.1 (2026-12-26)

### Fixed

- A name in the `macros` option now also replaces the builtins that the first expansion stage reads, as in KaTeX: the accents `\v`, `\'` and their kin, `\cdots`, `\underline` and `\TextOrMath`. Before, `macros: ["\\v": "a"]` left `\v` an accent.

### Compatibility

The public Swift API, fonts and deployment targets are unchanged from 1.2.0. Output changes only for formulas whose `macros` option redefines one of these builtins. The CLI reports version 1.2.1.

## 1.2.0 (2026-12-23)

The fonts this package ships are read and shaped by [Swift-Typography](https://github.com/ThorFuchs/Swift-Typography) 0.3.2 on every platform ([ADR 0005](Docs/ADR-0005-TYPOGRAPHY-BACKEND.md), #20). Math keeps the MATH table, KaTeX metrics, layout and fallback.

### Changed

- Glyph contours of the fonts this package ships come from [Swift-Typography](https://github.com/ThorFuchs/Swift-Typography) on Linux and in the SVG output on Apple platforms (migration step M1 of #20, [ADR 0005](Docs/ADR-0005-TYPOGRAPHY-BACKEND.md)). `SwiftMathNative` now depends on Swift-Typography 0.3.1 and, through it, on Swift-Fonts. Linux output of the KaTeX fonts changes where a contour has an implied on-curve point: it is now exact (95.5 font units instead of 95), at most 0.0207 pt at the corpus' sizes. STIX Two and IBM Plex output, the goldens and the Quartz output are unchanged. `SWIFT_MATH_TYPOGRAPHY_OUTLINES` is gone.
- Glyph lookup, advances and ink of the fonts this package ships come from Swift-Typography on every platform (migration step M2): its cmap lookup, `hmtx` advance, and as ink the box Core Text reports, the stored `glyf` box for TrueType and the control box for CFF. Output and goldens are unchanged.
- Text in the pinned text faces (STIX Two Text, IBM Plex) is shaped by Swift-Typography on every platform (migration step M3), which shapes with HarfBuzz on Linux and Core Text on Apple platforms. The script is left to the backend (`TextScript.automatic`), as before. Ascent, descent and x-height come from the face's `hhea` and `OS/2` tables through Swift-Typography. On macOS and iOS these point values now match Linux exactly; some SVG numbers change in their last digits (12.3 instead of 12.299999999999999).
- Linux opens FreeType only for installed fonts that draw text characters the shipped fonts lack (migration step M4); the package's own HarfBuzz module is gone. `libharfbuzz-dev` and `libfreetype-dev` stay build requirements, for Swift-Typography.

### Compatibility

The public Swift API, math layout, fonts and deployment targets are unchanged from 1.1.1. The native goldens of all three font sets render as recorded on Linux and macOS. SVG output changes in three ways: glyph contours no longer repeat a closing line before `Z`; KaTeX glyph coordinates move by at most 0.01 pt where implied TrueType midpoints had been truncated; and on macOS and iOS some text positions and sizes change in their last digits (12.3 instead of 12.299999999999999). The new dependency is Swift-Typography `.upToNextMinor(from: "0.3.2")`, and through it Swift-Fonts. The CLI reports version 1.2.0.

## 1.1.1 (2026-12-22)

SwiftMath Gallery now uses a white π from STIX Two Math on a violet background. The same mark appears on the new Swift Math Engine Home screen.

### Gallery

- Open the [documentation](https://thorfuchs.github.io/Swift-Math-Engine/), [API reference](https://thorfuchs.github.io/Swift-Math-Engine/#reference) and GitHub repository directly from Home.
- Explore live formulas on neutral Liquid Glass. Home and Playground use the system background, and the Home controls adapt to narrow windows.
- Build the [Gallery](https://github.com/ThorFuchs/Swift-Math-Engine/tree/1.1.1/Examples/SwiftMathGallery) with Xcode 27 for macOS, iPadOS or iOS 27.

### Compatibility

The public Swift API, math layout, fonts, exports and deployment targets are unchanged from 1.1.0. The CLI reports version 1.1.1.

## 1.1.0 (2026-12-21)

A minor release: formulas for Word (OMML) and OpenDocument (ODF), and the macros of the render options in the language service. Code written for 1.0 compiles unchanged: the public API only gains declarations, and `Diagnostic.Component` keeps the cases of 1.0. The native drawing, its fonts and the KaTeX compatibility are unchanged.

### Added

- `SwiftMathOMML`: Office Math (OMML) for Word documents, on macOS, iOS and Linux. `OMMLEngine.render(_:mode:options:budgets:policy:links:)` returns an `OMMLDocument` with the `m:oMath` element, an `m:oMathPara` for display formulas, the equation tag, the link target, the fidelity and diagnostics with source spans; `OMMLExportPolicy.strict` fails instead of approximating ([ADR 0003](Docs/ADR-0003-OMML-OUTPUT.md)). Its diagnostics have the component `.notation` and a feature ID that starts with `omml.`; `Diagnostic.Component` keeps the cases of 1.0, so code that switches over it still compiles.
- `swift-math render --format omml [--strict]`.
- OMML: pre-scripts written as `{}_a^b X` are an `m:sPre` on `X`, so Word shows no placeholder box for the empty base.
- `SwiftMathODF`: formulas for OpenDocument files (ODF 1.4), on macOS, iOS and Linux. `ODFEngine.render(_:mode:options:budgets:policy:links:)` returns an `ODFDocument` with one MathML `math` element that holds MathML 3, a StarMath 5.0 annotation for LibreOffice and the TeX source, the `content.xml` of a formula object, the equation tag, the link target, the fidelity and diagnostics with source spans; `ODFExportPolicy.strict` fails instead of approximating ([ADR 0004](Docs/ADR-0004-ODF-OUTPUT.md)). Its diagnostics have the component `.notation` and a feature ID that starts with `odf.`.
- `swift-math render --format odf [--strict]`.
- `SwiftMathLanguageService` knows the macros of its `options`: completion suggests them before KaTeX's commands with the same prefix (detail "Your macro"), hover shows their replacement text, signature help covers their `#1` to `#9` arguments, and tokens classify them as functions instead of unknown commands. `Command.expansion` holds a macro's replacement text, nil for KaTeX's own commands.
- `Command.markdown`: the Markdown description hover shows for a command.

### Fixed

- `SwiftMathLanguageService`: the note on a command KaTeX doesn't support reads as its own sentence ("Undefined control sequence: \bbox. KaTeX does not support \bbox."), without a repeated "Not supported".

### Coverage

- `Tools/Coverage/omml.sh` validates the OMML of every accepted corpus input against the ECMA-376 schemas and Word's rules, with a ledger and a golden corpus: 41,406 valid, 87.4 % exact.
- `Tools/Coverage/odf.sh` validates the ODF formula of every accepted corpus input against the MathML 3 schema, embeds the fixtures in a document checked against the ODF 1.4 schema, and has LibreOffice read every StarMath annotation, with a ledger and a golden corpus: 41,406 valid, LibreOffice reads all of them into the same characters, 85.5 % exact.
- `Tools/Coverage/odf.sh` reports a LibreOffice process that converted nothing at all, with its exit status and error output, and runs that batch once more; each formula is still compared, and a second failure is reported for every formula of the batch.

### Repository

These changes are outside the package's products; its API and output are unchanged.

- Gallery Playground: Inspect and Export take a snapshot of the source, style and size as typed at that moment instead of the preview that settles 250 ms after the last keystroke, so an action right after an edit, a preset or a style switch no longer uses an older source or mixes it with a newer style. The inspector follows the typed source, problems select text only while they describe the text in the editor, and work that finishes out of order is dropped. `PlaygroundSettler` holds this logic; its tests drive the debounce with a controlled sleep ([#28](https://github.com/ThorFuchs/Swift-Math-Engine/issues/28)).
- The README opens with formula images drawn by `swift-math` itself (light and dark), the three fonts side by side and screenshots of the Gallery, and a quick start. `Scripts/Docs/showcase.sh` redraws the images.
- `Examples/QuickStart`: the smallest program that renders one formula as MathML, Typst, SVG, PNG and PDF, on macOS and Linux. Linux CI runs it.
- SwiftMath Gallery: an app icon (IBM Plex Math's integral sign), the hardened runtime, and `-GalleryScene` launch arguments that open it on the scenes of its screenshots (`Scripts/screenshots.sh`, in an iPad simulator).
- The new Gallery DMG workflow builds the Gallery for the Mac as a signed, notarized disk image (`Docs/GALLERY-RELEASE.md`). It runs only by hand and attaches only an image that is notarized, stapled and accepted by Gatekeeper; releases carry the image once a rehearsal has been verified.
- The README no longer offers the Gallery as a download; it says how to build it from source. It marks `SwiftMathOMML` and `SwiftMathODF` as available from 1.1.0.
- SwiftMath Gallery: the 40 documented commands that draw no ink by themselves (spaces, struts, line controls, definitions, a comment, `\tiny`) show a labelled demonstration beside a control without the command, with a short explanation and a “Try example” action that opens it in the playground; the card keeps its documented or edited source, and a valid formula with an empty box is no longer shown as an error. Its tests draw all 1,424 catalogue examples in the three fonts: 1,384 draw by themselves and 40 have a demonstration (#27).

### Documentation

- The architecture study *Inside mathematical typesetting* (paper 1.0) in [Docs/Papers](Docs/Papers/README.md), and three DocC articles that draw on it: *How math fonts shape layout* (`SwiftMathNative`), *Where browser layout begins* (`SwiftMathML`) and *Preserving editable math* (`SwiftMathTypst`).

## 1.0.1 (2026-12-17)

A patch release: primes in STIX Two and IBM Plex.

### Fixed

- STIX Two and IBM Plex drew primes in a superscript tiny and far too high: `f'(x)`, `a''`, `a^{\prime}` and `x^{y'}`. An OpenType math font draws its prime (U+2032) already raised and small, ready to sit beside the nucleus; the engine raised and shrank it a second time. In script and scriptscript style, primes (U+2032 to U+2034, U+2057) now take the font's script-style variant from its `ssty` feature, as TeX engines with OpenType math fonts do: STIX Two's `minute.ssty` and `minute.ssty2`, IBM Plex Math's `uni2032.ssty1`. The KaTeX fonts, MathML and Typst are unchanged; the native goldens of STIX Two and IBM Plex change for the inputs with primes.

## 1.0.0 (2026-12-17)

The first stable release. It is 1.0.0-rc.3 without changes: its public API, recorded in `Docs/API/`, is now stable, and from here on a change that breaks it needs a new major version. CHANGELOG.md lists the changes since 0.1.0 under its three release candidates: one failure type and homogeneous API (rc.3), Typst export and the editor products (rc.2), and the first complete API (rc.1).

## 1.0.0-rc.3 (2026-12-16)

The third release candidate of 1.0.0, after an audit before 1.0. The engines now share one failure type and read alike (see Changed: this breaks code written for rc.2), Unicode input is read as KaTeX reads it, text characters the math fonts lack are drawn with an installed font, and 388 of the 390 inputs from KaTeX 0.19.1's own tests render as in KaTeX.

### Added

- Text characters that the selected math fonts lack, such as CJK, Cyrillic, Hangul or `€` (`\text{試験}`, `\text{Привет}`, `5€`), are drawn with an installed font, as a browser draws them for KaTeX: Core Text's font cascade on Apple platforms, fontconfig on Linux, matching the text's family, weight and slant. On KaTeX fonts the character takes its height and depth from `M`, as in KaTeX. `FormulaRenderer(textFallback: .disabled)` fails on such characters instead, so that output stays the same on every system; the CLI's `--no-system-fonts` does the same. On Linux, `SwiftMathNative` now also needs `libfontconfig-dev`. Coverage probes and goldens render without the fallback.

### Changed

Breaking changes to the public API, so that the engines read alike (they need this release):

- One failure type: `FormulaFailure` replaces `MathMLFailure`, `TypstMathFailure` and `RenderFailure`. Its `stage` is `request`, `source`, `resources`, `layout`, `export`, `drawing`, `output` or `cancelled` (the native stages `projection` and `mathML` are now `layout` and `export`). `RenderOptions.validate()` and `EngineBudgets.validate()` throw it too, and `ContractError` is no longer public; decoding a negative or non-finite geometry value throws `DecodingError.dataCorrupted`.
- `TypstMathEngine` and `TypstMathDocument` are `TypstEngine` and `TypstDocument`, like `MathMLEngine` and `MathMLDocument`; `TypstDocument.display: Bool` is `mode: MathMode`.
- `FormulaEditing.init(display:options:)` is `init(mode:options:)`, and `MathLanguageService.init(options:mode:)` is `init(mode:options:)`; both default to `.inline`, as the engines do (the language service defaulted to display style).
- `ReferenceExample.display` and `ReferenceCatalogue.Example.display` are `mode: MathMode`, and `ReferenceCatalogue.katex` is `katexVersion`. `SwiftMathReference` now re-exports `SwiftMathModel` for `MathMode`.
- MathML provenance is an option of the MathML outputs, not of KaTeX's options: `MathMLEngine.render(_:mode:options:budgets:provenance:)` and `OutputFormat.presentationMathML(provenance:)` replace `RenderOptions.provenance`. Write `.presentationMathML()` where you wrote `.presentationMathML`.
- `RenderRequest.source` is `tex`, as its initializer's label; `RenderResult.revision` is removed.
- MathML output marks its `<math>` element with `class="swiftmath"`, and the stylesheet selects on it, instead of the `data-swiftmath-presentation="W26.M.presentation.v1"` attribute.
- New: `SourceSpan.range(in:)` and `utf16Range(in:)` convert a diagnostic's UTF-8 span into a `String` range and into UTF-16 offsets for text views and the Language Server Protocol.

Other changes:

- `swift-math`: `check` takes all of KaTeX's render options (`--trust`, `--max-expand`, `--color-is-text-color` and the rest), since they change how a formula parses. The exit status tells the kind of problem: 2 for a formula that is not valid KaTeX, 3 for a valid formula the engine does not support, 4 for an input or budget limit (`Docs/CLI.md`). `--version` is the same as `version`, and the version comes from one place that CI checks against this changelog (`Scripts/CI/version.py`). Errors outside a formula start with `swift-math:` and name the file and reason ("cannot read f.tex: no such file or directory") instead of a Foundation error. Colours take `#rgb`, `#rrggbb` and `#rrggbbaa`, with or without `#`, in every option. A trailing `\r\n` is not part of the formula.
- A command that KaTeX does not define either fails with KaTeX's message, "Undefined control sequence: \foo", and the code `invalidSyntax` instead of `unsupportedFeature`. A command that KaTeX defines but the engine does not support in that place says so ("\frac is not supported in text mode"), and an unsupported character is named with its code point ("Unsupported character in text mode: 試 (U+8A66)").
- Diagnostics no longer use the engine's internal vocabulary (release codenames such as "W26", "selection", "registry", "slice"); about sixty messages of the parser are reworded, for example "Unsupported array column specification" or "No such environment: foo". A character without metrics in the KaTeX fonts is reported as in KaTeX: "No character metrics for '|' (U+007C) in style 'Main-Italic'".

### Fixed

- `\cdots` followed by a closing delimiter or punctuation (`)`, `]`, `\}`, `\rangle`, `\right`, `\bigr`, `,`, `;`, `.` and the rest of KaTeX's `spaceAfterDots`) was rejected as unsupported in every output, and so were `\dotsb`, `\dotsm` and `\dotsi`, which go through `\cdots`. Everyday formulas such as `a_1,\cdots,a_n` or `(x_1,\cdots,x_n)` failed. As in KaTeX, these dots are now followed by a thin space.
- Inputs from KaTeX 0.19.1's own tests that were rejected now render as in KaTeX: `\begingroup … \endgroup` (a scope for `\def`, also inside `\text`), `\cr` followed by `[` (the bracket is content, since `\cr` is `\\\relax`), `\newline[…]` and `\\ [` likewise, and row distances such as `\\[1cm]`, `\\[2mm]` or `\\[2mu]` in every TeX unit, not only `pt`, `em` and `ex`. An unknown unit fails with KaTeX's "Invalid unit".
- `\operatorname` with an operator, a fraction or a symbol that is not a letter in its name (`\operatorname{x\sum\frac a b}`) was rejected; as in KaTeX, those keep their own form inside the name. Repeated rules of mixed style on one table boundary (`\hline\hdashline`, `{|:c}`, three rules) were rejected in MathML; they now keep the first rule's style there, as KaTeX's own MathML does, and draw every rule natively.
- In `\text`, `\phantom`, `\hphantom`, `\vphantom`, `\smash` and `\reflectbox` were rejected, and so were text accents on `\i` and `\j` (`\text{\'\i}`).
- Unicode input that KaTeX reads was rejected. As in KaTeX, superscript and subscript characters now become scripts (`x²` is `x^{2}`, `x₁²` is `x_{1}^{2}`), precomposed accented letters become accent commands (`é` is `\acute{e}`, `ǘ` stacks two accents), and any other non-ASCII character, in math or in `\text`, is set as text (`試`, `€`, `\text{Привет}`, Persian digits). MathML and Typst export them, and the native renderers draw characters that their fonts lack with an installed font (see Added).
- Text inside a math font command was rejected (`\mathbf{\text{…}}`, `\mathsf{\KaTeX}`); as in KaTeX the text stays upright and ignores the outer font. In `\text`, `\underline` was rejected; it now underlines text, braced or not (`\text{\underline x}`). A letter followed by combining accents (`e` followed by U+0301 COMBINING ACUTE ACCENT, `e̋`) becomes the accent command, in math and in text.
- Two inputs that KaTeX rejects were accepted: a definition as a script (`2^\def\foo{1}2`, now "Got function '\def' with no arguments as superscript") and a size cut by `\relax` (`\kern2\relax em`).
- Typst: `px` was converted at 96 pixels per inch; as in KaTeX it is now a big point. A one-column `subarray` or `\substack` inside a matrix cell no longer writes line breaks, which Typst ignores in cells.
- `MathMLEngine` no longer returns the exporter's internal notes (such as "Presentation MathML requires its exact W26 stylesheet …") in `MathMLDocument.diagnostics`. Every rendered formula carried at least one; they described the exporter's internal targets, not the formula. `diagnostics` is now empty for a formula that renders, as `RenderResult.diagnostics` already was. The MathML coverage gate counts an accepted input with diagnostics as a failure.
- STIX Two and IBM Plex drew no text longer than 1,024 characters, such as a long `\text{…}` or a long formula shown as its source with `throwOnError: false`: the render failed at the `projection` stage with "Invalid shared text run". Longer text is now shaped in runs of 1,024 characters.
- Failures caused inside the engine carry readable messages, such as "Limit exceeded: PNG dimensions or pixel limit" or "Budgets must be positive", instead of internal values such as `limitExceeded("…")` or `OpenTypeProjectionFailure(code: …)`. This applies to `RenderFailure`, `MathMLFailure`, `TypstMathFailure` and the language service's problems.

### Documentation

- Guides for every product: publishing MathML on the web, placing formulas in text, rendering untrusted formulas, formulas in SwiftUI layouts, formulas of a document in an editor or language server, building a formula editor, building an in-app reference and writing a Typst document. `SwiftMathSwiftUI` has its own migration guide from 0.1.
- Every public function, initializer and subscript documents its parameters, result and errors; `Tools/API/api.py` now fails when one does not.
- `Scripts/CI/doc-examples.py` compiles every Swift example of the README, the DocC catalogs and the documentation comments against the public API; CI runs it on Linux and macOS. Five examples that did not compile are fixed.
- `Docs/CLI.md` is a reference for the `swift-math` command, with its exit statuses.
- Corrections: `MathMLDocument.stylesheet` is empty for a formula shown as its source text; `links: true` (and `--links`) makes Typst links only of `\href` and `\url` that the trust policy trusts.
- `.spi.yml` lists all seven library products for the Swift Package Index's documentation.

### Coverage

- The coverage corpus has a fourth source, KaTeX 0.19.1's own tests: every input of `test/katex-spec.ts` that must parse or build, and every case of the screenshotter's `ss_data.yaml` (vendored under `ThirdParty/KaTeX-0.19.1/Source/test`). A new negative gate (`Tools/Coverage/rejected.py`) fails when the engine accepts an input that KaTeX's tests expect to fail; none is accepted now.

### Maintenance

- The vendored KaTeX 0.19.1 files live in one folder, `ThirdParty/KaTeX-0.19.1`; its `PIN.json` lists every file with its digest, and `Scripts/CI/katex-pin.py` checks them in CI. The stale archive records of the old pin are gone.
- Internal types and files no longer carry release codenames (`W24Contract` is `SourceContract`, `OpenTypeW26DotlessContract` is `OpenTypeDotlessContract`, and so on); test files follow. Unused declarations and two dead files are removed, and the build has no compiler warnings.
- The test suite writes its artefacts below one variable, `SWIFT_MATH_TEST_OUTPUT`, instead of a set of `RHOE_*` variables.

## 1.0.0-rc.2 (2026-12-14)

The second release candidate of 1.0.0. It adds four products for editors and documents, and makes the engines' failures readable as text. The API of rc.1 is unchanged, except that `Diagnostic.Component` has a new case, `typst`: a `switch` over it without `default` needs that case.

### Added

- `SwiftMathLanguageService`, a new product for editors and language servers: `MathLanguageService` reports the parser's diagnostics with UTF-16 ranges, completes commands and environments (with Language Server Protocol snippets and plain insert text), gives signature help and hover, classifies tokens for semantic highlighting, and pairs braces, `\left`/`\right` and `\begin`/`\end`. Its command table comes from KaTeX 0.19.1's own tables and documentation (`Tools/LanguageService/make_commands.cjs`); the Linux CI job checks that it is current.
- `SwiftMathEditing`, a new product for apps with a formula editor: `FormulaEditing` turns the language service's answers into a text view's underlines, highlight.js scopes, accepted suggestions and UTF-16 offsets. It was the SwiftMath Gallery's `Editing` package.
- `SwiftMathReference`, a new product with the examples of KaTeX 0.19.1's Supported Functions page and Support Table (`ReferenceCatalogue`), for in-app references; it finds the examples that use a command or environment. It was the SwiftMath Gallery's catalogue (`Tools/Reference/make_catalogue.py` rebuilds it).
- `SwiftMathTypst`, a new product that exports formulas as native Typst math for Typst 0.15.1 (ADR 0002). `TypstMathEngine` keeps KaTeX's classes, spacing, delimiter sizes, limits and table layout, reports each construct without an exact Typst form as an approximation with its source span, and fails on approximations with `TypstExportPolicy.strict`. `TypstFontPreset` gives document preambles for IBM Plex, STIX Two and New Computer Modern. `Diagnostic.Component` has the new case `typst`. The CLI has `--format typst` with `--strict` and `--links`. CI compiles every accepted corpus input with Typst and checks a ledger (`Docs/Coverage/ledger-typst.json`) and a golden corpus (`Tools/Coverage/typst.sh`).

- `TypstMathFailure`, `MathMLFailure` and `RenderFailure` conform to `LocalizedError` and `CustomStringConvertible`: `errorDescription`, `localizedDescription` and `description` are the failure's `message`, so a host that reports an error as text shows the reason instead of the whole structure.

## 1.0.0-rc.1 (2026-12-13)

The first release candidate of 1.0.0, and the first published release: 0.1.0 is not available as a tag. It renames the public API after a review, completes KaTeX 0.19.1 coverage for MathML and all three fonts, and qualifies the engine on its floor operating systems.

### Breaking changes before 1.0

The API review before 1.0.0-rc.1 renamed and trimmed the public API. There are no deprecated aliases: 1.0 starts with the new names only.

- The product and module `SwiftMathStructural` is now `SwiftMathML`.
- Native rendering types lose the `Headless` prefix: `HeadlessEngine` → `FormulaRenderer`, `HeadlessRequest` → `RenderRequest`, `HeadlessResult` → `RenderResult`, `HeadlessFailure` → `RenderFailure`, `HeadlessStage` → `RenderFailure.Stage`, `HeadlessOutput` → `OutputFormat`, `HeadlessColor` → `RGBAColor`, `HeadlessViewport` → `RenderViewport`, `HeadlessTextFace` → `TextFace`, `HeadlessOpenTypeResources` → `MathFontResources`, `HeadlessOpenTypeFontData` → `MathFontData`. `FormulaRenderer(openTypeResources:)` is `FormulaRenderer(fontResources:)`.
- `HeadlessBackend` is `MathFont`, and its case `.openType` is `.stixTwo` (with `.kaTeXFonts` and `.ibmPlex`). `RenderResult.backend` is `font`; `MathView(_:font:…)` replaces the `backend:` label. The CLI option `--backend` is `--font katex|stix|plex`; the aliases `opentype` and `ibm-plex` are gone.
- `HeadlessMode` is gone: requests take the model's `MathMode`. The typealias `HeadlessBudgets` is gone: use `EngineBudgets`.
- `QuartzPDFArtifact` is `RenderedFormula`, `QuartzCoordinates` is `RenderedFormula.Coordinates`, `FormulaViewport` is `RenderedFormula.Viewport`, and `RenderResult.nativePDF` is `renderedFormula`.
- `MathDisplayListView` is `RenderedFormulaView`, with one initializer: `RenderedFormulaView(_:accessibilityLabel:tintsWithPrimary:)`, where `tintsWithPrimary` defaults to true as before.
- The model's `Backend` enum is `Diagnostic.Component`, and `Diagnostic.backend` is `component`. Its cases `quartz` and `core` are `drawing` and `mathML`.
- `TrustPolicy.commands` (the static set of commands that need trust) is `TrustPolicy.trustableCommands`; the instance property `commands` is unchanged.
- `RenderResult` has one `revision` string for cache keys in place of `compilerProducer`, `rendererRevision` and `mathMLProducer`. Its format is not part of the API.
- `SourceKey` is no longer public, and neither are `SourceSpan.source`, `SourceSpan.init`, or `documentID` and `revision` on `RenderRequest`. A span is its UTF-8 `start` and `end`.
- The initializers of `Measure`, `MathPoint`, `MathRect` and `FormulaMetrics` are no longer public: these values come from the engine.

### Platforms

- The `Runtime qualification` workflow builds the coverage probes and a SwiftUI and output-format probe with Xcode 27 and runs them on macOS 15 and in the oldest iOS 18 Simulator, against the same ledgers and golden corpus ([Tools/Qualification](Tools/Qualification/README.md)). Both passed, on macOS 15.8.3 and in the iOS 18.5 Simulator. `Docs/PLATFORMS.md` says what this proves.

### Strict mode

- SwiftMath has no `strict` option; the `RenderOptions` documentation and the README now say how it behaves. KaTeX's non-strict constructs that SwiftMath implements, such as a trailing `%` comment, are accepted without a warning, as with KaTeX's `strict: "ignore"`. Accented Unicode letters in math mode are rejected as unsupported, where KaTeX's default accepts them with a warning.

### Render options

- `maxExpand` (default 1000, as in KaTeX) bounds the macro expansions of one formula; `nil` lifts KaTeX's limit. `globalGroup` makes definitions outside any group global. `MathMLDocument.macros` and `RenderResult.macros` return the caller's macros with the formula's global definitions, to pass to the next formula. The CLI has `--max-expand`.

### Source profile

- The public profile now tries every internal grammar in turn: the standard grammar, all shared macro grammars, the macro built-in, definition and structure grammars, and for inline formulas the text grammars. It also falls back when an accepted source fails in MathML export, or in native projection or layout.

### MathML export

- Negative spaces `\!`, `\negthinspace`, `\negmedspace` and `\negthickspace` export as MathML: an empty `mspace` with a negative inline-start margin.
- Row distances `\\[…]` export in every table environment, not only in `align*`, `gather*`, `alignat*` and `split`. They follow KaTeX's row model. Before, arrays and matrices with a row distance fell back to a macro grammar that printed the distance as text.
- Two solid rules on one table boundary (`\hline\hline`, `||`) export as a double rule.
- Documents without these constructs keep their earlier stylesheet bytes.

### Robustness

- Library code no longer traps on input it does not expect: force unwraps, `try!`, `as!` and `preconditionFailure` in `Sources/` are replaced by thrown errors, fallbacks or checked casts. This covers malformed OpenType font data (a null table offset, mismatched coverage counts), missing text faces, polygon and decoration bounds, and internal parser states.
- `RenderOptions.errorColor` and the other hex colors accept only ASCII hex digits. Before, fullwidth digits such as `#ｃｃ0000` passed the check.
- `Scripts/CI/crash-sites.py` fails CI when a new trap site appears in `Sources/` without a `// checked:` comment that says why it cannot trap.

### Performance

- `MathMLEngine.render` reads the registry and builds its compiler and exporters once per process instead of on every call. Short formulas render about 50 times faster. `FormulaRenderer` shares the registry and the compiler's font-recipe index in the same way.
- `FormulaRenderer` prepares fonts once per process instead of on every render. Before, each render read and hashed the font files, decoded the STIX MATH table, measured hundreds of glyphs with CoreText and recomputed the registry selections. Those results depend only on the pinned fonts and the registry; font owners are still created per request and stay bound to their thread.

### Coverage

- CI runs a KaTeX 0.19.1 coverage gate on every push (`Tools/Coverage`). It renders about 41,000 KaTeX-accepted inputs through the public `MathMLEngine`, compares the result with `Docs/Coverage/ledger.json`, and fails on any regression or unrecorded gain.
- Coverage is complete: all 2,934 command surfaces, 1,456 documentation examples and 217 fixtures export as MathML.
- A second gate on macOS renders the same inputs through `FormulaRenderer` as PDF with each of the three fonts and checks them against `Docs/Coverage/ledger-native-katex-fonts.json`, `ledger-native-opentype.json` and `ledger-native-ibm-plex.json`. Every input that exports as MathML also draws natively in all three fonts.

### Documentation

- `Docs/COVERAGE-PLAN.md` lists what has to be built for full KaTeX 0.19.1 coverage, and records progress.
- DocC documentation for `SwiftMathML`, `SwiftMathNative` and `SwiftMathSwiftUI`: an overview of each product and a documentation comment on every public declaration. `Scripts/CI/docs.sh` builds it; CI builds it on Linux and macOS with warnings as errors, and `Tools/API/api.py` fails on an undocumented public declaration.
- `NOTICE` lists the bundled third-party material and its licences. `SECURITY.md` says how to report a vulnerability and what counts as one. `CONTRIBUTING.md` lists the checks CI runs and how to update what they record.

### Tests

- The test inputs the suite reads live in `Tests/Fixtures`. Tests that write evidence write to a temporary directory unless an evidence variable names one; nothing is written into the checkout. `Scripts/CI/test.sh` no longer links folders into the checkout.
- `Docs/API` records the public API per module on Linux and macOS. CI compares it with the compiler's symbol graphs (`Tools/API/api.py`); an API change fails until the baseline is updated with it.

## 0.1.0 (2026-12-09)

An early development release. It is not available as a tag, so no package can depend on it; its notes stay here as a record.

### Platforms

- Deployment floors are now macOS 15 and iOS 18. They were macOS 27.
- Linux builds `SwiftMathStructural`.
- A CI workflow runs on every push. It tests on Linux and macOS, and it builds an outside client at the macOS 15 and iOS 18 floors, including an iOS Simulator build.

### Products and naming

- All modules are named `SwiftMath*`, and every product has the name of its module. The `RhoeMath*` names are gone.
- There are three products:
  - `SwiftMathStructural`: `MathMLEngine`, TeX to Presentation MathML, on every platform.
  - `SwiftMathNative`: `HeadlessEngine`, TeX to PDF, PNG or MathML, on macOS and iOS.
  - `SwiftMathSwiftUI`: `MathDisplayListView`, on macOS and iOS. It re-exports `SwiftMathNative`.
- All other modules are internal to the package.

### Source profile

- There is one public source profile. The standard math grammar runs first. If it rejects the source, the macro and text grammar runs. The versioned profiles and routes are internal.
- `HeadlessRequest(tex:…)` creates a request on this profile.

### Dependencies

- `swift-crypto` is required `from: "5.2.0"`, not exactly 5.2.0. It is linked only on Linux.
