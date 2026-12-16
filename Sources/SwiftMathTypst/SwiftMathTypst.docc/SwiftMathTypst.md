# ``SwiftMathTypst``

Native Typst math from KaTeX formulas, for documents that Typst typesets.

## Overview

`SwiftMathTypst` converts a TeX formula, as KaTeX 0.19.1 reads it, into native Typst math: `\frac{a}{b}` becomes `frac(a, b)`, not an image. Typst then typesets the formula with the document's own fonts, so it searches, copies, scales and hyphenates like the text around it. It runs in-process on macOS, iOS and Linux.

```swift
import SwiftMathTypst

let engine = TypstMathEngine()
let document = try engine.render(#"x^2 + \frac{1}{\sqrt{x}}"#, mode: .display)
document.markup     // $ x^(2)\+frac(1, sqrt(x)) $
document.fidelity   // .exact
```

Characters are written as themselves, escaped (`\+`, `\∑`), not by Typst's symbol names, so a symbol always means the character KaTeX draws. The export reads the same grammar as the other outputs, macros and `\def` included, and keeps KaTeX's look: the atom classes and the spacing between them, the sizes of `\big` delimiters, limits on operators, and the alignment and gaps of matrices and environments. The output is written for Typst ``TypstMathEngine/typstVersion``; CI compiles every accepted input of the coverage corpus, more than 40,000 formulas, with that version and checks it against a ledger and a golden corpus.

### Fidelity

Most formulas have an exact Typst form: the same structure, classes and spacing as KaTeX, with glyphs from the document's math font. A few constructs have none, such as commutative diagrams, `\vphantom` or under-accents. They are exported as close as Typst allows, the result's ``TypstMathDocument/fidelity`` is ``TypstMathDocument/Fidelity/approximate``, and ``TypstMathDocument/diagnostics`` holds one warning per approximation with its source span. With ``TypstExportPolicy/strict`` an approximation fails the render instead, so that a host can fall back to an image of the formula.

### Equation numbers

Typst numbers whole equations, so `\tag` is not part of the body. A single tag is returned as ``TypstMathDocument/tag`` for the document to place; the tags of several lines are dropped with a warning.

### Safety

The output is embedded in documents as Typst source, so it never carries code from the formula: `#` appears only in the exporter's fixed templates, and the formula's text only as escaped characters and strings. Links from `\href` and `\url` become Typst links only when the caller asks for them with `links: true` and the render options' ``TrustPolicy`` trusts them.

### Fonts

``TypstFontPreset`` gives a document preamble that matches one of the engine's fonts: IBM Plex, STIX Two, or New Computer Modern, the Computer Modern design of KaTeX's fonts, which is built into Typst.

## Topics

### Essentials

- <doc:WritingATypstDocument>
- ``TypstMathEngine``
- ``TypstMathDocument``
- ``TypstMathFailure``
- ``TypstExportPolicy``
- ``TypstFontPreset``

### Options

- ``RenderOptions``
- ``TrustPolicy``
- ``MathMode``

### Shared with the renderers

- ``Diagnostic``
- ``SourceSpan``
- ``EngineBudgets``
- ``ContractError``
- ``FormulaMetrics``
- ``MathRect``
- ``MathPoint``
- ``Measure``
- ``DrawingPoints``
- ``DrawingPointUnit``
- ``MathUnit``
