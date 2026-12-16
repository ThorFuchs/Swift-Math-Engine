# Publishing formulas on the web

Put KaTeX formulas into HTML pages as MathML, with one stylesheet per page and shared definitions.

## Overview

Browsers draw MathML themselves, with the page's math font, so a formula in a page costs no image, no script and no web font of its own. ``MathMLEngine`` writes the `<math>` element and the CSS it needs; a site generator or a server inserts both into its pages.

### Render each formula

Render inline formulas with ``MathMode/inline`` and displayed ones with ``MathMode/display``. The engine is a value without state, so one engine serves every formula and every thread.

```swift
import SwiftMathML

let engine = MathMLEngine()
let inline = try engine.render(#"e^{i\pi} + 1 = 0"#, mode: .inline)
let display = try engine.render(#"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}"#, mode: .display)

let page = """
<style>\(display.stylesheet)</style>
<p>Euler's identity \(inline.markup) and the Gaussian integral:</p>
\(display.markup)
"""
```

The markup carries the TeX source as an `application/x-tex` annotation, so a reader can copy the formula's source, and assistive technologies read the MathML.

### Include the stylesheet once

``MathMLDocument/stylesheet`` is the same for every formula of a release, so a page includes it once, in its `<head>` or in a shared CSS file. A formula that is shown as its source text, because it did not parse and ``RenderOptions/throwOnError`` is false, needs no stylesheet: it is empty then.

### Report errors, or show the source

By default a formula that does not parse throws ``FormulaFailure``. Its ``FormulaFailure/diagnostics`` hold KaTeX's message and the source span, in UTF-8 bytes, so a build log can point at the formula:

```swift
import SwiftMathML

do {
    _ = try MathMLEngine().render(#"\frac{1}{"#)
} catch let failure as FormulaFailure {
    for diagnostic in failure.diagnostics {
        let span = diagnostic.spans.first.map { "\($0.start)..<\($0.end)" } ?? "?"
        print("\(diagnostic.code): \(diagnostic.message) at bytes \(span)")
    }
}
```

A page that should never fail to build sets `throwOnError` to false, as KaTeX does: the formula then appears as its source text in ``RenderOptions/errorColor``, and the same diagnostics are in ``MathMLDocument/diagnostics``.

### Share definitions across a page

KaTeX keeps one `macros` object for a page, so a `\gdef` in one formula is known in the next. Do the same by passing each result's ``MathMLDocument/macros`` to the next formula:

```swift
import SwiftMathML

let engine = MathMLEngine()
var options = RenderOptions(macros: [#"\RR"#: #"\mathbb{R}"#])
var markup: [String] = []
for source in [#"\gdef\norm#1{\lVert #1 \rVert}"#, #"\norm{x} \in \RR"#] {
    let document = try engine.render(source, mode: .display, options: options)
    markup.append(document.markup)
    options.macros = document.macros
}
```

With ``RenderOptions/globalGroup`` set to true, `\def` and `\newcommand` at a formula's outer level are carried on as well, as with KaTeX's option of the same name.

### Map output back to the source

Rendering with `provenance: true` keeps, on every element, the source span it came from (`data-origin`) and a node id (`data-node`). An editor's preview uses them to highlight the TeX of the element under the pointer. Leave it off for published pages: it makes the markup larger.

### Untrusted input

Formulas from readers of a site can be large or adversarial. ``EngineBudgets`` bounds the work of each render, and its defaults suit such input; a formula over a budget fails with a `resourceExhausted` diagnostic instead of using more time or memory. `\href`, `\url` and the `\html…` commands take effect only as ``TrustPolicy`` allows; by default nothing is trusted, as in KaTeX.

```swift
import SwiftMathML

let options = RenderOptions(throwOnError: false, trust: .links, maxSize: 10, maxExpand: 200)
let comment = try MathMLEngine().render(#"\href{https://katex.org}{\KaTeX}"#, options: options)
```
