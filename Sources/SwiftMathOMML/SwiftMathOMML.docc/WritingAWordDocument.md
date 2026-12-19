# Writing a Word document

Put KaTeX formulas into the main part of a `.docx` file: namespaces, inline and display formulas, equation numbers, links and a fallback for the rare formula without an exact OMML form.

## Overview

A converter from Markdown or another markup to Word writes the text as WordprocessingML runs and each formula as the Office Math that ``OMMLEngine`` returns. Word then typesets the formulas with the document's math font, as editable equations.

### Declare the namespaces

``OMMLDocument/oMath`` and ``OMMLDocument/oMathPara`` use the prefixes `m` (Office Math) and `w` (WordprocessingML) without declaring them, so that a document declares them once on its root element. ``OMMLDocument/namespaces`` maps each prefix to its namespace.

```swift
import SwiftMathOMML

let declarations = OMMLDocument.namespaces.sorted { $0.key < $1.key }
    .map { #" xmlns:\#($0.key)="\#($0.value)""# }
    .joined()
let root = "<w:document\(declarations)><w:body>"
```

### Inline and display formulas

Render a formula inside a paragraph with ``MathMode/inline`` and put ``OMMLDocument/oMath`` between the paragraph's runs. Render a formula of its own paragraph with ``MathMode/display`` and write ``OMMLDocument/oMathPara`` as the paragraph's content; ``OMMLDocument/element`` picks the right one for the mode.

```swift
import SwiftMathOMML

let engine = OMMLEngine()
let inline = try engine.render(#"E = mc^2"#, mode: .inline)
var body = "<w:p><w:r><w:t xml:space=\"preserve\">Einstein's relation </w:t></w:r>"
body += inline.oMath
body += "<w:r><w:t xml:space=\"preserve\"> holds for a body at rest.</w:t></w:r></w:p>"
let display = try engine.render(#"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}"#, mode: .display)
body += "<w:p>" + display.element + "</w:p>"
```

Word centres a display formula. With KaTeX's `fleqn` option set in the render options, the formula's `m:oMathPara` aligns it left. Word does not allow an `m:oMath` inside another or a line break inside math; the exporter never writes either.

### Equation numbers

Office Math numbers no equations, so `\tag` is not part of the math. A formula's single tag comes back as ``OMMLDocument/tag``, such as `(3)`, and the writer places it, for example at a right tab stop after the formula:

```swift
import SwiftMathOMML

let tagged = try OMMLEngine().render(#"E = mc^2 \tag{3}"#, mode: .display)
var paragraph = "<w:p><w:pPr><w:tabs><w:tab w:val=\"right\" w:pos=\"9638\"/></w:tabs></w:pPr>"
paragraph += tagged.oMath
if let tag = tagged.tag {
    paragraph += "<w:r><w:tab/><w:t>\(tag)</w:t></w:r>"
}
paragraph += "</w:p>"
```

The tags of a multi-line environment, such as `align` with a number per row, are dropped with a warning.

### Links

By default `\href` and `\url` export their content and drop the target with a note. With `links: true`, and when the render options' ``TrustPolicy`` trusts the link, a link around the whole formula comes back as ``OMMLDocument/linkTarget``. The writer adds it to the part's relationships and wraps the formula in a `w:hyperlink` with that relationship's id.

### Approximations and a fallback

A few constructs have no exact OMML form, such as negative space, an explicit math class, size commands or commutative diagrams. By default they are exported as close as OMML allows; ``OMMLDocument/fidelity`` is then ``OMMLDocument/Fidelity/approximate``, and ``OMMLDocument/diagnostics`` holds one warning per approximation, with its source span in UTF-8 bytes.

A document that must not show an approximation uses ``OMMLExportPolicy/strict``, which fails such a formula with the stage ``FormulaFailure/Stage/export``, and falls back to an image. On a platform with `SwiftMathNative`, draw the formula as PNG, store it in the package and reference it from a `w:drawing`; the TeX source makes a good alternative text.

```swift
import SwiftMathOMML

enum Formula {
    case math(String)
    case image(tex: String)
}

func formula(for tex: String) throws -> Formula {
    do {
        return .math(try OMMLEngine().render(tex, mode: .display, policy: .strict).element)
    } catch let failure as FormulaFailure where failure.stage == .export {
        return .image(tex: tex)
    }
}
```

### Macros across formulas

Definitions with `\gdef` or `\global` hold for the rest of a document in KaTeX. ``OMMLDocument/macros`` returns the render options' macros with the formula's global definitions; pass them as the next formula's `macros`.
