<!-- swift-banner:start -->
<h1 align="center" id="swift-math-engine">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Identity/compact/dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Identity/compact/light.svg">
    <img alt="Swift Math Engine" src="Docs/Identity/compact/light.png" width="100%">
  </picture>
</h1>
<!-- swift-banner:end -->

[![Release](https://img.shields.io/github/v/release/ThorFuchs/Swift-Math-Engine)](https://github.com/ThorFuchs/Swift-Math-Engine/releases/latest)
[![CI](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/Swift-Math-Engine/actions/workflows/ci.yml)
[![Swift 6.4](https://img.shields.io/badge/Swift-6.4-F05138.svg)](Docs/PLATFORMS.md)
[![Platforms](https://img.shields.io/badge/platforms-macOS%2015%20%7C%20iOS%2018%20%7C%20Linux-blue.svg)](Docs/PLATFORMS.md)
[![KaTeX 0.19.1](https://img.shields.io/badge/KaTeX-0.19.1-329894.svg)](Docs/COVERAGE-PLAN.md)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

**Write a formula once. Draw it natively or keep it editable.**

**KaTeX-compatible input in Swift.** Parse the formulas, macros and environments that KaTeX 0.19.1 accepts, on macOS, iOS and Linux, without JavaScript or a web view. The editor support and every renderer share the same grammar.

**Typesetting driven by the font.** Use the KaTeX metrics for compatibility, or let the OpenType MATH tables of STIX Two Math and IBM Plex Math set fraction spacing, radicals and growing delimiters.

**Editable equations across formats.** Generate native Typst math and Presentation MathML, or draw SVG, PDF and PNG. Starting with Swift Math Engine 1.1.0, document writers can also embed Office Math for Word and OpenDocument formula objects.

One formula, three results:

| | `\frac{1}{\sqrt{x}}` |
| --- | --- |
| Drawn natively (SVG, PDF, PNG) | the engine measures and places every glyph with the font you choose |
| Presentation MathML | an `mfrac` with an `msqrt` as its denominator, laid out by the browser |
| Office Math, OpenDocument (from 1.1.0) | an `m:f` with an `m:rad`, or MathML with a StarMath annotation, editable in the receiving office application |
| Typst | `$ frac(1, sqrt(x)) $`, laid out by Typst with the document's math font |

Rendering untrusted input is bounded in time and memory. Compatibility is measured against KaTeX 0.19.1 and its corpus, not claimed for all of LaTeX; an editable export reports every part it can only approximate.

**Architecture study:** [Inside mathematical typesetting, paper 1.0 (PDF, 13 pages)](Docs/Papers/Swift-Math-Engine.pdf) · [single-column PDF (22 pages)](Docs/Papers/Swift-Math-Engine-single-column.pdf) · articles: [How math fonts shape layout](Sources/SwiftMathNative/SwiftMathNative.docc/HowMathFontsShapeLayout.md), [Where browser layout begins](Sources/SwiftMathML/SwiftMathML.docc/WhereBrowserLayoutBegins.md), [Preserving editable math](Sources/SwiftMathTypst/SwiftMathTypst.docc/PreservingEditableMath.md)

[Website](https://thorfuchs.github.io/Swift-Math-Engine/) · [Quick start](#quick-start) · [Gallery app](#the-gallery-app) · [Documentation](#documentation) · [Command line](Docs/CLI.md) · [KaTeX coverage](Docs/COVERAGE-PLAN.md) · [Platforms](Docs/PLATFORMS.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## What it draws

<table>
<tr>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/gauss-dark.png"><img src="Docs/Images/showcase/gauss-light.png" width="184" alt="The Gaussian integral"></picture></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/fourier-dark.png"><img src="Docs/Images/showcase/fourier-light.png" width="263" alt="The Fourier transform"></picture></td>
</tr>
<tr>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/matrix-dark.png"><img src="Docs/Images/showcase/matrix-light.png" width="294" alt="An m by n matrix"></picture></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/cases-dark.png"><img src="Docs/Images/showcase/cases-light.png" width="229" alt="The absolute value as cases"></picture></td>
</tr>
<tr>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/diagram-dark.png"><img src="Docs/Images/showcase/diagram-light.png" width="144" alt="A commutative diagram"></picture></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/fraction-dark.png"><img src="Docs/Images/showcase/fraction-light.png" width="240" alt="The golden ratio as a continued fraction"></picture></td>
</tr>
<tr>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/braces-dark.png"><img src="Docs/Images/showcase/braces-light.png" width="280" alt="An underbrace with colours, an extensible arrow and a box"></picture></td>
<td align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/maxwell-dark.png"><img src="Docs/Images/showcase/maxwell-light.png" width="370" alt="Maxwell's equations, aligned"></picture></td>
</tr>
<tr>
<td align="center" colspan="2"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/chemistry-dark.png"><img src="Docs/Images/showcase/chemistry-light.png" width="452" alt="Zinc ions, zinc hydroxide and tetrahydroxozincate in equilibrium, written with \ce"></picture></td>
</tr>
</table>

Every formula above is drawn by this package's `swift-math` from KaTeX input, on Linux, with the KaTeX fonts ([`Scripts/Docs/showcase.sh`](Scripts/Docs/showcase.sh) makes them).

- **All of KaTeX 0.19.1:** its 2,934 command forms, every example of its documentation and its environments (`aligned`, `pmatrix`, `cases`, `CD`, `array`, …), macros, `\def`, colours, boxes and Unicode input.
- **Chemistry:** formulas, reactions and quantities in the notation of mhchem, such as `\ce{SO4^2- + Ba^2+ -> BaSO4 v}` and `\pu{123 kJ//mol}`, as KaTeX's mhchem extension reads them, without anything to load. [How to write them](Sources/SwiftMathML/SwiftMathML.docc/WritingChemicalFormulas.md).
- **Eight outputs from one parse:** Presentation MathML with its CSS, SVG, PDF, PNG, a SwiftUI view, native Typst math, and from 1.1.0 Office Math (OMML) for Word documents and formulas for OpenDocument files that LibreOffice edits.
- **Three fonts:** the KaTeX fonts, STIX Two and IBM Plex, packaged and pinned by hash. The same layout on macOS, iOS and Linux, checked in CI against the same golden drawings.
- **Safe for untrusted input:** time, memory and macro-expansion budgets on every render; links and HTML commands only when trusted, as in KaTeX.
- **Editor support:** diagnostics with KaTeX's messages, completion, signature help, hover and semantic tokens, from the same parser that renders.

### Three fonts

The same formula, `\zeta(s) = \sum … , \quad f'(x) = \lim …`, in each font:

| Font | Drawn by SwiftMath |
| --- | --- |
| KaTeX fonts (`.kaTeXFonts`) | <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/fonts-katex-dark.png"><img src="Docs/Images/showcase/fonts-katex-light.png" width="602" alt="The zeta function and a derivative in the KaTeX fonts"></picture> |
| STIX Two (`.stixTwo`) | <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/fonts-stix-dark.png"><img src="Docs/Images/showcase/fonts-stix-light.png" width="579" alt="The same formula in STIX Two"></picture> |
| IBM Plex (`.ibmPlex`) | <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/showcase/fonts-plex-dark.png"><img src="Docs/Images/showcase/fonts-plex-light.png" width="584" alt="The same formula in IBM Plex"></picture> |

### The Gallery app

[![Download SwiftMath Gallery 1.1.1 for Mac](https://img.shields.io/badge/Download-Gallery%201.1.1%20for%20Mac-514096?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/ThorFuchs/Swift-Math-Engine/releases/download/1.1.1/SwiftMath-Gallery-1.1.1.dmg)

Apple silicon · macOS 27 or later · Signed and notarized · [SHA-256 checksum](https://github.com/ThorFuchs/Swift-Math-Engine/releases/download/1.1.1/SwiftMath-Gallery-1.1.1.dmg.sha256)

[SwiftMath Gallery](Examples/SwiftMathGallery/README.md) draws every example of KaTeX's documentation and of the chemical notation live, in any of the three fonts or all three side by side, with a playground for your own formulas and an inspector for their measurements. It is a SwiftUI app for macOS, iPadOS and iOS 27, in Liquid Glass.

<table>
<tr>
<td align="center" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/gallery/home-dark.png"><img src="Docs/Images/gallery/home-light.png" width="250" alt="The home page: a famous formula on Liquid Glass"></picture><br><sub>Home</sub></td>
<td align="center" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/gallery/compare-dark.png"><img src="Docs/Images/gallery/compare-light.png" width="250" alt="KaTeX fonts, STIX Two and IBM Plex side by side"></picture><br><sub>Compare fonts</sub></td>
<td align="center" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/gallery/playground-dark.png"><img src="Docs/Images/gallery/playground-light.png" width="250" alt="The Schrödinger equation in the playground, in every font"></picture><br><sub>Playground</sub></td>
</tr>
<tr>
<td align="center" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/gallery/examples-dark.png"><img src="Docs/Images/gallery/examples-light.png" width="250" alt="The Environments section of KaTeX’s documentation"></picture><br><sub>Examples</sub></td>
<td align="center" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ThorFuchs/Swift-Math-Engine/main/Docs/Images/gallery/inspector-dark.png"><img src="Docs/Images/gallery/inspector-light.png" width="250" alt="A delimiter’s metrics in each font"></picture><br><sub>Inspector</sub></td>
</tr>
</table>

<sub>Screenshots from an iPad simulator, taken by <a href="Examples/SwiftMathGallery/Scripts/screenshots.sh"><code>Scripts/screenshots.sh</code></a>.</sub>

To build from source, open `Examples/SwiftMathGallery/App/SwiftMathGallery.xcodeproj` in Xcode 27 and run it on a Mac, iPad or iPhone. On macOS 27 or later you can also run `swift run --package-path Examples/SwiftMathGallery swift-math-gallery`.

## Quick start

Add the package to your `Package.swift`:

<!-- doc-examples: skip -->
```swift
.package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", from: "1.4.3")
```

| Product | Platforms | Entry point |
| --- | --- | --- |
| `SwiftMathML` | macOS 15, iOS 18, Linux | `MathMLEngine`: TeX to Presentation MathML |
| `SwiftMathNative` | macOS 15, iOS 18, Linux | `FormulaRenderer`: TeX to SVG, PDF, PNG or MathML |
| `SwiftMathSwiftUI` | macOS 15, iOS 18 | `MathView`, `RenderedFormulaView`; re-exports `SwiftMathNative` |
| `SwiftMathLanguageService` | macOS 15, iOS 18, Linux | `MathLanguageService`: diagnostics, completion, signature help, hover and semantic tokens for editors |
| `SwiftMathEditing` | macOS 15, iOS 18, Linux | `FormulaEditing`: underlines, colours, accepted suggestions and UTF-16 offsets for a formula editor's text view |
| `SwiftMathReference` | macOS 15, iOS 18, Linux | `ReferenceCatalogue`: the examples of KaTeX's documentation, for an in-app reference |
| `SwiftMathTypst` | macOS 15, iOS 18, Linux | `TypstEngine`: TeX to native Typst math, with font presets for Typst documents |
| `SwiftMathOMML` | macOS 15, iOS 18, Linux | `OMMLEngine`: TeX to Office Math (OMML), editable equations in Word documents. From 1.1.0. |
| `SwiftMathODF` | macOS 15, iOS 18, Linux | `ODFEngine`: TeX to ODF 1.4 formulas (MathML with StarMath), editable in LibreOffice. From 1.1.0. |
| `swift-math` (executable) | macOS, Linux | Command-line checks and rendering |

All other modules are internal to the package.

[`Examples/QuickStart`](Examples/QuickStart/README.md) is a complete program that renders one formula in every format; `cd Examples/QuickStart && swift run QuickStart` runs it on macOS or Linux.

## Documentation

Each product has DocC documentation: an overview, guides for its common tasks, and every public declaration with its parameters, result and errors. It is published for the newest stable release at [thorfuchs.github.io/Swift-Math-Engine](https://thorfuchs.github.io/Swift-Math-Engine/), together with a quick start, the Gallery and the architecture study ([how it is published](Docs/DOCS-SITE.md)). Build it locally with `bash Scripts/CI/docs.sh`, or in Xcode with Product › Build Documentation.

| Product | Guides |
| --- | --- |
| `SwiftMathML` | Publishing formulas on the web; migrating from 0.1; architecture: where browser layout begins |
| `SwiftMathNative` | Placing formulas in text; rendering formulas from untrusted sources; migrating from 0.1; architecture: how math fonts shape layout |
| `SwiftMathSwiftUI` | Formulas in SwiftUI layouts; migrating from 0.1 |
| `SwiftMathLanguageService` | Formulas in a document (editors and language servers) |
| `SwiftMathEditing` | Building a formula editor |
| `SwiftMathReference` | Building an in-app reference |
| `SwiftMathTypst` | Writing a Typst document; architecture: preserving editable math |
| `SwiftMathOMML` | Writing a Word document (from 1.1.0) |
| `SwiftMathODF` | Writing an OpenDocument file (from 1.1.0) |

The guides are in `Sources/<Product>/<Product>.docc`. Every Swift example in them, in this README and in the documentation comments compiles in CI against the public API (`python3 Scripts/CI/doc-examples.py`). The [command-line reference](Docs/CLI.md) covers `swift-math`, and the [changelog](CHANGELOG.md) lists every change, with the breaking changes before 1.0 first.

## Usage

```swift
import SwiftMathML

let document = try MathMLEngine().render(#"x^2 + \frac{1}{\sqrt{x}}"#, mode: .display)
print(document.markup)      // <math ...>
print(document.stylesheet)  // CSS that the markup expects
```

The markup carries only what browsers and the stylesheet read, plus the TeX source as an `application/x-tex` annotation. `render(_:mode:options:budgets:provenance:)` with `provenance: true` also keeps the source span and node id of every element (`data-origin`, `data-node`), for tools that map output back to the source; `FormulaRenderer` takes it as `.presentationMathML(provenance: true)`.

Both engines take KaTeX's render options as `RenderOptions`:

```swift
import SwiftMathML
import SwiftMathNative

let options = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#], throwOnError: false, errorColor: "#cc0000")
let markup = try MathMLEngine().render(#"\RR^n"#, options: options).markup
let png = try FormulaRenderer().render(RenderRequest(tex: #"\RR^n"#, output: .png(.stixTwo, pixelsPerPoint: 2), options: options))
```

- `macros` behave like KaTeX's own builtins: a definition in the source of the same name wins.
- With `throwOnError: false`, a formula that does not parse renders as its source text in `errorColor`, and the errors are in the result's `diagnostics`.
- `trust` decides, as in KaTeX, whether `\href`, `\url`, `\htmlClass`, `\htmlId`, `\htmlStyle` and `\htmlData` take effect. By default nothing is trusted and these commands draw their name in `errorColor`. `.links` trusts `\href` and `\url` for http, https, mailto and relative URLs; `.all` is KaTeX's `trust: true`; `TrustPolicy(commands:protocols:)` picks both sets. A trusted link becomes an `href` on its row in MathML; the PNG, SVG, PDF and SwiftUI outputs draw its body without a link. The `\html…` commands draw their body, as in KaTeX's MathML output: their attributes exist only in HTML. `\includegraphics` stays untrusted, since an image cannot be drawn.
- `colorIsTextColor: true` makes `\color{c}{x}` take an argument, like `\textcolor`, as in KaTeX. A `\color` macro of your own wins.
- `maxSize` caps, in ems of the current size, every length a user gives (`\rule`, `\kern` and the other spaces, `\raisebox`, row gaps). It applies to the PNG, SVG, PDF and SwiftUI outputs; MathML keeps the lengths as written, since the browser sizes them.
- `minRuleThickness`, in ems, is the thinnest a fraction bar, radical vinculum, overline, underline, box frame or array rule is drawn, in every output.
- `maxExpand` is the most macro expansions in one formula (default 1000), KaTeX's guard against a macro that expands forever, such as `\def\a{\a}\a`. `nil` lifts KaTeX's limit; the budgets' `expansionSteps` still stops a runaway formula. A `maxExpand` above that budget raises the budget with it.
- `globalGroup: true` makes the formula's outermost level KaTeX's global group: `\def` and `\newcommand` outside any group then define for later formulas too, as `\gdef` always does. Every result carries `macros`: your macros with the formula's global definitions, as KaTeX leaves them in its `macros` object. Pass them to the next formula to share definitions across a document. A definition that a macro string cannot express (delimited parameters, or a parameter its body never uses) is not carried.
- SwiftMath has no `strict` option. It accepts KaTeX's non-strict constructs that it implements, such as a `%` comment at the end of a formula, without a warning, as KaTeX does with `strict: "ignore"`. Unicode input is read as KaTeX reads it, without its warnings: `x²` is `x^{2}`, an accented letter such as `é` is `\acute{e}` in math, and other characters are set as text.
- `leqno: true` puts equation tags on the left. `fleqn: true` sets tagged display equations flush left in the native outputs; KaTeX applies it only through CSS, so MathML leaves it to the stylesheet.

The command-line tool has the same options: `--macro`, `--no-throw`, `--error-color`, `--provenance`, `--trust` (KaTeX's `trust: true`), `--color-is-text-color`, `--max-size EMS`, `--min-rule-thickness EMS`, `--max-expand N`, `--leqno` and `--fleqn` ([reference](Docs/CLI.md)).

```swift
import SwiftMathNative

// SVG, PDF or PNG; the same call on macOS, iOS and Linux.
let svg = try FormulaRenderer().render(
    RenderRequest(tex: #"\frac{1}{\sqrt{x}}"#, mode: .display, output: .svg(.stixTwo)))
try svg.data.write(to: URL(fileURLWithPath: "formula.svg"))
```

```swift
import SwiftUI
import SwiftMathSwiftUI

HStack(alignment: .firstTextBaseline) {
    Text("Area")
    MathView(#"\pi r^2"#, font: .ibmPlex, pointSize: 17)
}
```

```bash
echo '\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}' | swift run swift-math render --format png --display -o gauss.png
```

Native output draws with one of three fonts, chosen with `MathFont` (`--font katex|stix|plex` on the command line):

- `.kaTeXFonts`: the KaTeX fonts.
- `.stixTwo`: STIX Two Math and STIX Two Text.
- `.ibmPlex`: IBM Plex Math and IBM Plex Serif.

Both OpenType fonts draw `\textsf` and `\texttt` in IBM Plex Sans and IBM Plex Mono. All fonts are packaged and pinned by hash. IBM Plex comes unmodified from [IBM/plex](https://github.com/IBM/plex) under the SIL Open Font License.

The fonts are read, shaped and outlined by [Swift-Typography](https://github.com/ThorFuchs/Swift-Typography), with Core Text on Apple platforms and HarfBuzz and FreeType on Linux. Apple platforms draw with Quartz, Linux with Cairo. Both read the same fonts and draw the same layouts: CI checks every accepted input of the coverage corpus against the same golden drawings on both. On Linux, install `libfreetype-dev`, `libharfbuzz-dev`, `libcairo2-dev`, `libfontconfig-dev` and `pkg-config` (Debian and Ubuntu names). Text characters that the math fonts lack, such as `\text{試}`, are drawn with an installed font, found with Core Text or fontconfig (see `TextFallback`).

### Editor support

`SwiftMathLanguageService` helps people write formulas in an editor. Its diagnostics come from the parser that renders, so an editor marks exactly what will not render, with KaTeX's message. Completion, signature help and hover come from KaTeX 0.19.1's own tables: every command with its arguments, the character of each symbol, and the example and section of KaTeX's documentation. Tokens for semantic highlighting and pairs of braces, `\left`/`\right` and `\begin`/`\end` hold up while a formula is half typed. Offsets count UTF-16 code units, as text views and the Language Server Protocol do.

```swift
import SwiftMathLanguageService

let service = MathLanguageService()
service.diagnostics(in: #"\frac{a}{b"#)                 // the unclosed brace
service.completions(in: #"\fr"#, at: 3)?.suggestions   // \frac{$1}{$2} first
```

[Swift-Math-LSP](https://github.com/ThorFuchs/Swift-Math-LSP) serves it as a KaTeX language server to any editor that speaks the Language Server Protocol.

An app with its own formula editor adds `SwiftMathEditing`, which turns the service's answers into what a text view draws (underlines, highlight.js scopes, the text after accepting a suggestion), and `SwiftMathReference`, the examples of KaTeX's documentation for an in-app reference. Neither depends on a UI framework.

### Typst

`SwiftMathTypst` turns a formula into native Typst math for documents that Typst typesets, so the formula takes the document's font and stays text. It keeps KaTeX's look: atom classes, spacing, delimiter sizes, limits and the layout of matrices and environments. CI compiles every accepted input of the coverage corpus with Typst 0.15.1; 96 % look the same as in KaTeX, and the rest are reported as approximations with their source spans ([ADR 0002](Docs/ADR-0002-TYPST-OUTPUT.md)).

```swift
import SwiftMathTypst

let document = try TypstEngine().render(#"x^2 + \frac{1}{\sqrt{x}}"#, mode: .display)
print(document.markup)    // $ x^(2)\+frac(1, sqrt(x)) $
print(document.fidelity)  // exact
```

`policy: .strict` fails instead of approximating, `links: true` keeps trusted `\href` and `\url` as Typst links, and `TypstFontPreset` gives a preamble with fonts that match IBM Plex, STIX Two or KaTeX's Computer Modern. On the command line: `swift-math render --format typst [--strict] [--links]`.

### Word (OMML)

`SwiftMathOMML` is available from 1.1.0. It turns a formula into Office Math, the math that Word stores in a `.docx` file, so the formula stays an editable equation in the document's math font. It maps the formula's structure to Office Math objects: fractions, radicals, scripts, n-ary operators with their operands, functions, stretchy fences, matrices, equation arrays, accents, braces, boxes, colours and text. CI validates the output for every accepted input of the coverage corpus against the ECMA-376 schemas and Word's rules; 87 % have the same structure as in KaTeX, and the rest are reported as approximations with their source spans ([ADR 0003](Docs/ADR-0003-OMML-OUTPUT.md)).

```swift
import SwiftMathOMML

let document = try OMMLEngine().render(#"\frac{a}{b}"#, mode: .display)
print(document.element)   // <m:oMathPara><m:oMath><m:f>…</m:f></m:oMath></m:oMathPara>
print(document.fidelity)  // exact
```

The element uses the prefixes `m` and `w`, which the document declares once (`OMMLDocument.namespaces`). `policy: .strict` fails instead of approximating, and the equation tag comes back for the document to place. On the command line: `swift-math render --format omml [--strict]`.

### OpenDocument (ODF)

`SwiftMathODF` is available from 1.1.0. It turns a formula into a formula object for an OpenDocument file (ODF 1.4), which LibreOffice opens as an editable formula. ODF stores formulas as MathML, but LibreOffice imports MathML only in part, so the `math` element holds the formula three times: as MathML 3 without CSS for every reader, as a StarMath annotation, which LibreOffice reads instead, and as the TeX source. CI validates the MathML of every accepted input of the coverage corpus against the MathML 3 schema, has LibreOffice read every StarMath annotation, and checks an embedding document against the ODF 1.4 schema; 85 % have the same structure as in KaTeX, and the rest are reported as approximations with their source spans ([ADR 0004](Docs/ADR-0004-ODF-OUTPUT.md)).

```swift
import SwiftMathODF

let document = try ODFEngine().render(#"\frac{a}{b}"#, mode: .display)
print(document.starMath)    // {{a} over {b}}
print(document.contentXML)  // Object 1/content.xml of a formula object
```

The writer packages `contentXML` as a formula object (`ODFDocument.mediaType`) or puts `math` into a `draw:object` of a flat document. `policy: .strict` fails instead of approximating, and the equation tag comes back for the document to place. On the command line: `swift-math render --format odf [--strict]`.

### Source profile

There is one public source profile: KaTeX 0.19.1 input, read by one grammar ([ADR 0001](Docs/ADR-0001-ONE-GRAMMAR.md)). Macros, `\def` and KaTeX's built-in macros are expanded before parsing, and the same grammar reads math and `\text{…}`. Input the engine does not implement fails with an `unsupportedFeature` diagnostic instead of being drawn differently from KaTeX.

## Status and compatibility

The current release is `1.4.3`. The first stable release was `1.0.0`. The public API follows [semantic versioning](https://semver.org): a change that breaks it needs a new major version, and the [changelog](CHANGELOG.md) lists every change. Compatibility is measured against KaTeX 0.19.1 and its coverage corpus; it is not a claim of complete TeX or MathML compatibility.

The coverage corpus of KaTeX 0.19.1 renders completely, as MathML and natively in all three fonts: 2,934 command forms, the 1,458 examples of KaTeX's documentation that KaTeX accepts, 204 chemical formulas and quantities, and 217 test fixtures. Of the 390 inputs from KaTeX 0.19.1's own tests, 388 render as in KaTeX, and none that those tests expect to fail is accepted. CI checks this on every push, and compares the KaTeX-fonts layout with KaTeX itself ([coverage](Docs/COVERAGE-PLAN.md)).

The engine concerns mathematical notation and its presentation, not symbolic algebra or numerical equation solving.

## Development and verification

The package builds with Swift 6.4 (Xcode 27 on Apple hosts) and supports these deployment floors:

| Platform | Minimum | Products |
| --- | --- | --- |
| macOS | 15 | All products |
| iOS | 18 | All products |
| Linux | Swift 6.4 | `SwiftMathML`, `SwiftMathNative`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML` and `SwiftMathODF` (from 1.1.0), `swift-math` |

The SwiftUI product needs Apple frameworks and is absent on Linux. The [platform statement](Docs/PLATFORMS.md) lists the products per platform, the API requirements behind the floors, and what CI verifies; [Actions](https://github.com/ThorFuchs/Swift-Math-Engine/actions) shows the runs.

Run the test suite with `bash Scripts/CI/test.sh`. It gives the tests that write evidence a temporary output directory and runs one timing-sensitive test on its own. The test inputs live in `Tests/Fixtures`. [Releasing the Gallery](Docs/GALLERY-RELEASE.md) describes how the Gallery's disk image, its screenshots and the formula images of this README are made. [The documentation site](Docs/DOCS-SITE.md) describes how the DocC documentation, the landing page and the papers are published on GitHub Pages.

## Licence

Original project code is licensed under [Apache-2.0](LICENSE). Imported and bundled components, including font and notation resources, retain their applicable licence and notice requirements. [NOTICE](NOTICE) lists them. Their licences ship next to them: the KaTeX licence and font licence in `Sources/SwiftMathKaTeXResources/Resources`, and the STIX Two and IBM Plex OFL texts in `Sources/SwiftMathOpenTypeResources/Resources`.

## Related projects

The engine is part of an independent Swift document and publishing ecosystem. The following are related capabilities, not mandatory dependencies:

- [Swift-MD](https://github.com/ThorFuchs/Swift-MD) — modular Markdown compilation.
- [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) — Markdown parsing and typed syntax trees.
- [Swift-KaTeX](https://github.com/ThorFuchs/Swift-KaTeX) — mathematical formula rendering.
- [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) — diagram rendering.
- [Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) — exact data interchange.
- [Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) — syntax highlighting and the code editor of the gallery's playground.
- [Swift-LSP](https://github.com/ThorFuchs/Swift-LSP) — Language Server Protocol client and server for Swift editors.
- [Swift-Math-LSP](https://github.com/ThorFuchs/Swift-Math-LSP) — a KaTeX language server built on this engine.

Maintained by [Thorsten Fuchs](https://github.com/ThorFuchs).
