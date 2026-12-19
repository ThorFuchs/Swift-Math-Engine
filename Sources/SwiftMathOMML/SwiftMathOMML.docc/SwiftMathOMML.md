# ``SwiftMathOMML``

Office Math (OMML) from KaTeX formulas, for Word documents.

## Overview

`SwiftMathOMML` converts a TeX formula, as KaTeX 0.19.1 reads it, into Office Math Markup Language (ECMA-376 Part 1, §22.1), the math that Word stores in a `.docx` file. Word opens it as an editable equation, not an image: `\frac{a}{b}` becomes an `m:f` with a numerator and a denominator. It runs in-process on macOS, iOS and Linux.

```swift
import SwiftMathOMML

let engine = OMMLEngine()
let document = try engine.render(#"\sum_{i=1}^{n} i = \frac{n(n+1)}{2}"#, mode: .display)
document.element    // <m:oMathPara><m:oMath><m:nary>…</m:nary>…</m:oMath></m:oMathPara>
document.fidelity   // .exact
```

The export reads the same grammar as the other outputs, macros and `\def` included, and maps the formula's structure to Office Math objects: fractions, radicals, scripts and pre-scripts, n-ary operators with their limits and operand, functions such as `\sin` and `\lim`, stretchy fences with `\middle` separators, matrices with their column alignments, equation arrays for `aligned` and `gather`, accents, bars, braces, arrows with labels, boxes, phantoms, strike-outs, colours and text. Alphabets such as `\mathbb` or `\boldsymbol` become Unicode math alphanumerics, which Word, LibreOffice and converters keep.

### Fidelity

Office Math has its own spacing and takes its glyphs from the document's math font, Cambria Math by default. A formula is ``OMMLDocument/Fidelity/exact`` when its structure, characters, scripts, limits, fences, alphabets and colours are those of KaTeX. A few constructs have no OMML form, such as negative space, an explicit math class (`\mathrel{:}`), size commands, commutative diagrams or `\mathrlap`. They are exported as close as OMML allows, the result is ``OMMLDocument/Fidelity/approximate``, and ``OMMLDocument/diagnostics`` holds one warning per approximation with its source span. With ``OMMLExportPolicy/strict`` an approximation fails the render instead, so that a host can fall back to an image of the formula.

CI validates every accepted input of the coverage corpus, more than 40,000 formulas, against the ECMA-376 schemas and the rules Word adds to them, and checks the result against a ledger and a golden corpus.

### Equation numbers

Office Math has no equation numbers of its own, so `\tag` is not part of the OMML. A single tag is returned as ``OMMLDocument/tag`` for the document to place; the tags of several lines are dropped with a warning.

### Safety

The output is markup that a writer inserts into a document, so it never carries markup from the formula: elements and attributes come only from the exporter's fixed vocabulary, and the formula's text only as escaped character data. Characters that XML cannot hold are dropped. Links from `\href` and `\url` are returned as ``OMMLDocument/linkTarget`` only when the caller asks for them with `links: true` and the render options' ``TrustPolicy`` trusts them.

## Topics

### Essentials

- <doc:WritingAWordDocument>
- ``OMMLEngine``
- ``OMMLDocument``
- ``FormulaFailure``
- ``OMMLExportPolicy``

### Options

- ``RenderOptions``
- ``TrustPolicy``
- ``MathMode``

### Shared with the renderers

- ``Diagnostic``
- ``SourceSpan``
- ``EngineBudgets``
- ``FormulaMetrics``
- ``MathRect``
- ``MathPoint``
- ``Measure``
- ``DrawingPoints``
- ``DrawingPointUnit``
- ``MathUnit``
