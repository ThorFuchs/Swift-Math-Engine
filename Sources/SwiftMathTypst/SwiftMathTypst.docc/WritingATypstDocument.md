# Writing a Typst document

Turn a document with KaTeX formulas into Typst source: fonts, inline and display formulas, equation numbers and a fallback for the rare formula without an exact Typst form.

## Overview

A converter from Markdown or another markup to Typst writes the text as Typst markup and each formula as the math that ``TypstMathEngine`` returns. Typst then typesets the formulas with the document's own fonts, as part of the text.

### Choose the fonts

``TypstFontPreset`` gives the `#set` and `#show` rules for a document whose fonts match one of the engine's: IBM Plex, STIX Two, or New Computer Modern, the Computer Modern design of KaTeX's fonts. Put its ``TypstFontPreset/preamble`` at the top of the document. Only ``TypstFontPreset/computerModern`` is built into Typst; for the others, the host passes the font files to Typst, for example with `--font-path`.

```swift
import SwiftMathTypst

let engine = TypstMathEngine()
var typst = TypstFontPreset.computerModern.preamble + "\n\n"
typst += "= Energy\n\n"
let inline = try engine.render(#"E = mc^2"#, mode: .inline)
typst += "Einstein's relation \(inline.markup) holds for a body at rest.\n"
```

### Inline and display formulas

Render a formula inside a paragraph with ``MathMode/inline`` and a formula on its own line with ``MathMode/display``. ``TypstMathDocument/markup`` is the complete equation: `$x$` inline, `$ x $` in display, the form Typst reads as a block. ``TypstMathDocument/body`` is the math without `$`, for a writer that builds the equation itself.

### Equation numbers

Typst numbers whole equations, so `\tag` is not part of the math. A formula's single tag comes back as ``TypstMathDocument/tag``, such as `(3)`, and a document gives it to the equation as its numbering:

```swift
import SwiftMathTypst

let tagged = try TypstMathEngine().render(#"E = mc^2 \tag{3}"#, mode: .display)
let equation: String
if let tag = tagged.tag {
    equation = "#math.equation(block: true, numbering: _ => \"\(tag)\", \(tagged.markup))"
} else {
    equation = tagged.markup
}
```

Typst compiles this to the equation with `(3)` at the right margin. A document numbered by Typst instead sets `#set math.equation(numbering: "(1)")` and drops the tags. The tags of a multi-line environment, such as `align` with one `\tag` per row, are dropped with a warning.

### Approximations and a fallback

A few constructs have no exact Typst form, such as commutative diagrams, `\vphantom` and under-accents. By default they are exported as close as Typst allows; ``TypstMathDocument/fidelity`` is then ``TypstMathDocument/Fidelity/approximate``, and ``TypstMathDocument/diagnostics`` holds one warning per approximation, with its source span in UTF-8 bytes.

A document that must look exactly like KaTeX uses ``TypstExportPolicy/strict``, which fails such a formula with the stage ``TypstMathFailure/Stage/export``, and falls back to an image. On a platform with `SwiftMathNative`, draw the formula as SVG and include the file:

```swift
import SwiftMathTypst
import SwiftMathNative

func typst(for tex: String, number: Int) throws -> String {
    do {
        return try TypstMathEngine().render(tex, mode: .display, policy: .strict).markup
    } catch let failure as TypstMathFailure where failure.stage == .export {
        let svg = try FormulaRenderer().render(RenderRequest(tex: tex, mode: .display, output: .svg(.kaTeXFonts)))
        let file = "formula-\(number).svg"
        try svg.data.write(to: URL(fileURLWithPath: file))
        return "#align(center, image(\"\(file)\"))"
    }
}
```

### Links and safety

The output is Typst source, so it never carries code from the formula: `#` appears only in the exporter's fixed templates, and the formula's text only as escaped characters and strings. `\href` and `\url` become Typst links only with `links: true` and a ``TrustPolicy`` that trusts them, such as ``TrustPolicy/links``; with a trusted link and `links: false`, the content is exported and the target dropped. An untrusted link draws its name in the error colour, as in the other outputs. ``EngineBudgets`` and ``RenderOptions`` bound the work of each formula, as for the other outputs.

### Typst version

The output is written for Typst ``TypstMathEngine/typstVersion``. CI compiles every accepted input of KaTeX's coverage corpus with that version and checks the result against a ledger and a golden corpus, so a change of output shows up in review.
