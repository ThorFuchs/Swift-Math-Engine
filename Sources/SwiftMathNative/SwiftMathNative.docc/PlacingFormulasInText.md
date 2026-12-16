# Placing formulas in text

Align a drawn formula with the baseline of the text around it, at the size of that text.

## Overview

A formula in a sentence sits on the sentence's baseline, and parts of it reach below, such as the descender of a fraction. Every drawn result says where its baseline is, so a host can place the image exactly instead of centring it.

### Draw at the text's size

``RenderRequest/pointSize`` is the size of the formula's text, as the point size of a font. Use the size of the surrounding text, and ``MathMode/inline`` for a formula inside a line. ``RenderRequest/padding`` adds room around the ink, in points, so that accents and large operators are not cut off; it is 2 by default.

### Read the frame and the metrics

``RenderResult/viewport`` is the frame of the output in points, padding included, and the start of the formula's baseline in it, measured from the top left with y pointing down. ``RenderResult/metrics`` gives the formula's own size, without padding: its advance, its ascent above the baseline and its descent below it.

```swift
import SwiftMathNative

let result = try FormulaRenderer().render(
    RenderRequest(tex: #"\frac{a}{b}"#, output: .svg(.stixTwo), pointSize: 16))
if let viewport = result.viewport {
    // The image is viewport.width × viewport.height points. Its baseline is
    // viewport.baselineY points below its top edge.
    let belowBaseline = viewport.height - viewport.baselineY
    let html = #"<img src="formula.svg" style="vertical-align: -\#(belowBaseline)pt">"#
}
```

In HTML, a negative `vertical-align` of the distance from the baseline to the bottom edge puts the image's baseline on the line's. In a text layout engine, give the image an ascent of `baselineY` and a descent of `height - baselineY`.

### Pixels

A PNG is drawn at ``OutputFormat/png(_:pixelsPerPoint:)`` pixels per point: 2 for a Retina screen, 3 for a phone. ``RenderViewport/pixelWidth`` and ``RenderViewport/pixelHeight`` give its size in pixels; show it at ``RenderViewport/width`` by ``RenderViewport/height`` points. SVG and PDF are vector graphics and scale freely: SVG draws glyphs as paths and needs no fonts where it is shown, and PDF embeds the fonts.

### Colours

``RenderRequest/foreground`` colours glyphs and rules that the formula does not colour itself, and ``RenderRequest/background`` fills the frame of a PNG or SVG; a PDF needs a clear background. For dark mode, draw a second image with a light foreground, or use `SwiftMathSwiftUI`, which does this for you.

### The math axis

``FormulaMetrics/mathAxis`` is the height above the baseline of the line that fraction bars and the minus sign are centred on. Align it with the axis of a neighbouring formula, or with the middle of an operator drawn in text, to line up formulas that are drawn separately.
