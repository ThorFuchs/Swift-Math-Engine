# Writing an OpenDocument file

Put KaTeX formulas into an ODF text document: formula objects in a package, formulas in a flat document, equation numbers, links and a fallback for the rare formula without an exact form.

## Overview

A converter from Markdown or another markup to ODF writes the text as ODF paragraphs and each formula as a formula object: a `draw:frame` with a `draw:object` that holds the `math` element ``ODFEngine`` returns. LibreOffice then shows the formulas with the document's math font, as editable formulas. The packaging, the frame and its size stay with the writer.

### Formula objects in a package

In an `.odt` package each formula is a sub-document, such as `Object 1/content.xml`, whose root is the `math` element. ``ODFDocument/contentXML`` is that file. The writer lists the sub-document in `META-INF/manifest.xml` with ``ODFDocument/mediaType`` and references it from the text:

```swift
import SwiftMathODF

let document = try ODFEngine().render(#"E = mc^2"#, mode: .inline)
let files: [String: String] = ["Object 1/content.xml": document.contentXML]
let manifestEntries = """
    <manifest:file-entry manifest:full-path="Object 1/" manifest:media-type="\(ODFDocument.mediaType)"/>
    <manifest:file-entry manifest:full-path="Object 1/content.xml" manifest:media-type="text/xml"/>
    """
let frame = """
    <draw:frame draw:name="Formula 1" text:anchor-type="as-char">\
    <draw:object xlink:href="./Object 1" xlink:type="simple" xlink:show="embed" xlink:actuate="onLoad"/>\
    </draw:frame>
    """
```

LibreOffice sizes the frame itself when it opens the document; a writer that knows no size can leave `svg:width` and `svg:height` out.

### Formulas in a flat document

A flat ODF document (`.fodt`) has no package: the `math` element goes straight into the `draw:object`. ``ODFDocument/math`` declares the MathML namespace itself, so it needs no declaration on the document's root.

```swift
import SwiftMathODF

let engine = ODFEngine()
let inline = try engine.render(#"a^2 + b^2 = c^2"#, mode: .inline)
var text = "<text:p>Pythagoras: "
text += #"<draw:frame text:anchor-type="as-char"><draw:object>"# + inline.math + "</draw:object></draw:frame>"
text += "</text:p>"
let display = try engine.render(#"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}"#, mode: .display)
text += #"<text:p><draw:frame text:anchor-type="as-char"><draw:object>"# + display.math + "</draw:object></draw:frame></text:p>"
```

A display formula carries `display="block"`; the writer gives it a paragraph of its own and centres it with the paragraph's style.

### Equation numbers

StarMath numbers no equations, so `\tag` is not part of the formula. A formula's single tag comes back as ``ODFDocument/tag``, such as `(3)`, and the writer places it, for example after a tab in the formula's paragraph:

```swift
import SwiftMathODF

let tagged = try ODFEngine().render(#"E = mc^2 \tag{3}"#, mode: .display)
var paragraph = #"<text:p><draw:frame text:anchor-type="as-char"><draw:object>"# + tagged.math + "</draw:object></draw:frame>"
if let tag = tagged.tag {
    paragraph += "<text:tab/>" + tag
}
paragraph += "</text:p>"
```

The tags of a multi-line environment, such as `align` with a number per row, are dropped with a warning.

### Links

By default `\href` and `\url` export their content and drop the target with a note. With `links: true`, and when the render options' ``TrustPolicy`` trusts the link, a link around the whole formula comes back as ``ODFDocument/linkTarget``. The writer wraps the formula's frame in a `draw:a` with that target as `xlink:href`.

### Approximations and a fallback

A few constructs have no exact StarMath form, such as negative space, an explicit math class, labelled arrows, boxes or commutative diagrams. By default they are exported as close as StarMath allows; ``ODFDocument/fidelity`` is then ``ODFDocument/Fidelity/approximate``, and ``ODFDocument/diagnostics`` holds one warning per approximation, with its source span in UTF-8 bytes.

A document that must not show an approximation uses ``ODFExportPolicy/strict``, which fails such a formula with the stage ``FormulaFailure/Stage/export``, and falls back to an image. On a platform with `SwiftMathNative`, draw the formula as PNG or SVG, store it in the package and reference it from a `draw:image`; the TeX source makes a good `svg:desc`.

```swift
import SwiftMathODF

enum Formula {
    case math(String)
    case image(tex: String)
}

func formula(for tex: String) throws -> Formula {
    do {
        return .math(try ODFEngine().render(tex, mode: .display, policy: .strict).math)
    } catch let failure as FormulaFailure where failure.stage == .export {
        return .image(tex: tex)
    }
}
```

### Other readers

Readers other than LibreOffice take the MathML. It is plain MathML 3, without CSS, classes or attributes outside the standard, so converters and screen readers read it as written. The TeX annotation keeps the source for a round trip back to TeX.

### Macros across formulas

Definitions with `\gdef` or `\global` hold for the rest of a document in KaTeX. ``ODFDocument/macros`` returns the render options' macros with the formula's global definitions; pass them as the next formula's `macros`.
