# ``SwiftMathODF``

Formulas from KaTeX for OpenDocument files (ODF 1.4), editable in LibreOffice.

## Overview

`SwiftMathODF` converts a TeX formula, as KaTeX 0.19.1 reads it, into a formula for an OpenDocument file: a MathML `math` element as ODF 1.4 stores it in a formula object. LibreOffice opens it as an editable formula, not an image. It runs in-process on macOS, iOS and Linux.

```swift
import SwiftMathODF

let engine = ODFEngine()
let document = try engine.render(#"\sum_{i=1}^{n} i = \frac{n(n+1)}{2}"#, mode: .display)
document.starMath   // {sum from {i = 1} to {n} {i}} = {{n \( n + 1 \)} over {2}}
document.fidelity   // .exact
```

### One formula, three forms

ODF 1.4 stores formulas as MathML. LibreOffice, the main ODF application, imports MathML only in part: it drops accents, overlines, braces, the limits of `\lim` and alphabets. When a `math` element carries an annotation in StarMath, LibreOffice's own formula language, it reads that annotation instead. So ``ODFDocument/math`` holds the formula three times in one `semantics` element:

- MathML 3 presentation markup, without CSS or classes, for every other reader (``ODFDocument/mathML``),
- a `StarMath 5.0` annotation, which LibreOffice reads and edits (``ODFDocument/starMath``),
- an `application/x-tex` annotation with the TeX source.

The MathML and the StarMath come from the same tree, so they agree. The export reads the same grammar as the other outputs, macros and `\def` included, and maps fractions, radicals, scripts and pre-scripts, large operators with their limits and operand, functions such as `\sin` and `\lim`, stretchy fences with `\middle`, matrices with their column alignments, `cases`, `aligned` and `gather`, accents, braces, colours, alphabets and text.

### Fidelity

LibreOffice spaces formulas itself and takes its glyphs from the document's math font. A formula is ``ODFDocument/Fidelity/exact`` when its structure, characters, scripts, limits, fences, alphabets and colours are those of KaTeX. A few constructs have no StarMath form, such as negative space, an explicit math class (`\mathrel{:}`), labelled arrows, commutative diagrams, boxes or `\mathrlap`. They are exported as close as StarMath allows, the result is ``ODFDocument/Fidelity/approximate``, and ``ODFDocument/diagnostics`` holds one warning per approximation with its source span. With ``ODFExportPolicy/strict`` an approximation fails the render instead, so that a host can fall back to an image of the formula.

CI exports every accepted input of the coverage corpus, more than 40,000 formulas, validates the MathML against the MathML 3 schema and an embedding document against the ODF 1.4 schema, has LibreOffice read every StarMath annotation and compares what it reads with the MathML, and checks the result against a ledger and a golden corpus.

### Equation numbers

StarMath has no equation numbers, so `\tag` is not part of the formula. A single tag is returned as ``ODFDocument/tag`` for the document to place; the tags of several lines are dropped with a warning.

### Safety

The output is markup that a writer puts into a document, so it never carries markup from the formula: elements and attributes come only from the exporter's fixed vocabulary, and the formula's text, StarMath and TeX only as escaped character data. Characters that XML cannot hold are dropped. Links from `\href` and `\url` are returned as ``ODFDocument/linkTarget`` only when the caller asks for them with `links: true` and the render options' ``TrustPolicy`` trusts them.

## Topics

### Essentials

- <doc:WritingAnOpenDocumentFile>
- ``ODFEngine``
- ``ODFDocument``
- ``FormulaFailure``
- ``ODFExportPolicy``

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
