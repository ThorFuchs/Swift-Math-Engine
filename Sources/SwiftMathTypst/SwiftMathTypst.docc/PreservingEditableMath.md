# Preserving editable math

Keep a formula editable in another layout system, and decide what happens when that system has no exact form for part of it.

## Overview

A drawing fixes the geometry of a formula. An editable equation hands the structure to the receiving document, which lays it out with its own font. ``TypstEngine`` writes native Typst math: Typst sets the final glyphs and spacing, so an exact conversion can still differ in width from the engine's own drawing. With its default settings Typst draws math in New Computer Modern Math, a different design from the fonts of the native renderer; ``TypstFontPreset`` selects a matching one.

### Convert an ordinary formula

```swift
import SwiftMathTypst

let engine = TypstEngine()
let fraction = try engine.render(#"\frac{1}{\sqrt{x}}"#, mode: .display)
fraction.markup       // $ frac(1, sqrt(x)) $
fraction.fidelity     // .exact
fraction.diagnostics  // []
```

The square root stays an argument of the fraction. Compile the result inside the intended document, with its real font configuration, before you judge spacing.

### Convert a formula without an exact form

`\vphantom{x}y` reserves the height of `x` without drawing it or taking any width. Typst has no such construct, so the default policy writes the closest form it has and says so:

```swift
import SwiftMathTypst

let engine = TypstEngine()
let phantom = try engine.render(#"\vphantom{x}y"#, mode: .display)
phantom.markup       // $ #box(width: 0pt, hide($display(x)$))y $
phantom.fidelity     // .approximate
phantom.diagnostics  // one warning: \vphantom is drawn as a zero-width box
```

Each diagnostic carries the source span of the approximated part. Read ``TypstDocument/fidelity`` and ``TypstDocument/diagnostics`` before you insert the markup.

### Choose a policy

With ``TypstExportPolicy/strict`` an approximation fails the render with ``FormulaFailure``. The fraction converts as before; the phantom throws. Treat that failure differently from a rejected source: the formula is valid, only its target has no exact form. A host can then offer a drawing of the formula instead, or show the approximation with its warning and let the author decide.

```swift
import SwiftMathTypst

let engine = TypstEngine()
do {
    _ = try engine.render(#"\vphantom{x}y"#, mode: .display, policy: .strict)
} catch let failure as FormulaFailure {
    print(failure)
}
```

Keep the original TeX and its macros with the converted equation for later editing, and apply diagnostics only to the source revision that produced them. A single equation tag is returned separately in ``TypstDocument/tag``; the document decides where to place it. See <doc:WritingATypstDocument> for the surrounding document.

### Formula objects and documents

The same model applies to Word and OpenDocument from Swift Math Engine 1.1.0. `SwiftMathOMML` returns Office Math for one formula, and `SwiftMathODF` returns a formula object; each reports its own fidelity and diagnostics. Their guides, *Writing a Word document* and *Writing an OpenDocument file*, show how a document writer places those objects in a `.docx` or `.odt` container. The engine produces the formula; namespaces, packaging and the rest of the file belong to the document writer.

The exporters lose different things. For `\vphantom{x}y`, Office Math keeps the phantom; the OpenDocument export leaves it out with a warning, because LibreOffice has no zero-width phantom. LibreOffice 24.2 opened both formats and read `\frac{1}{\sqrt{x}}` back unchanged. Opening the files in Microsoft Word has not been tested.

These cases come from the architecture study [Inside mathematical typesetting](https://github.com/ThorFuchs/Swift-Math-Engine/blob/main/Docs/Papers/Swift-Math-Engine.pdf) (paper 1.0, PDF).
