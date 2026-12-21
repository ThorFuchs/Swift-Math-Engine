# How math fonts shape layout

Follow one fraction from the grammar through a font's MATH table to the measured drawing, and see why a host measures again after a font change.

## Overview

The parser decides what a formula is. The font decides where its parts go. Changing ``MathFont`` therefore changes the geometry of the same formula: the height of a fraction bar, the clearance over a radical, the size and position of a script. A host that keeps a measurement from one font and reuses it for another can clip or misplace a correct drawing.

### Start with the structure

`\frac{a}{b}` in display mode becomes a fraction with a numerator and a denominator. At this point nothing has a size. The same structure goes to every output: the native renderer measures it, `SwiftMathML` and `SwiftMathTypst` describe it for another layout system.

### Read the font's constants

The native renderer has two layout paths. With ``MathFont/kaTeXFonts`` it follows KaTeX's own metric tables, so its spacing matches KaTeX. With ``MathFont/stixTwo`` and ``MathFont/ibmPlex`` it reads the OpenType MATH table of the packaged font. Both fonts have 1,000 units per em; at 18 points one unit is 0.018 points.

| Constant (design units) | STIX Two Math | IBM Plex Math |
| --- | --- | --- |
| Math axis height | 258 | 262 |
| Fraction rule thickness | 68 | 66 |
| Display numerator shift / minimum gap | 640 / 150 | 774 / 198 |
| Display denominator shift / minimum gap | 640 / 150 | 698 / 198 |

The renderer scales each constant to the current style. For a display fraction it raises the numerator by the larger of two values: the font's shift, or the distance that keeps the minimum gap between the bottom of the numerator and the rule. The denominator moves down by the same rule.

### Watch the font change the result

At 18 points, STIX Two Math raises the numerator of `\frac{a}{b}` by 11.52 points and lowers the denominator by 11.52 points; in both cases the shift wins. IBM Plex Math raises the numerator by 13.932 points. Its denominator shift is 12.564 points, but the ascender of `b` would then come closer to the rule than the font's minimum gap allows, so the renderer lowers it until the gap is exactly 198 units, 3.564 points. The same input is about 4.9 points taller in Plex than in STIX.

Fonts also differ outside the MATH constants. A prime is designed raised and small; in a superscript an OpenType math font can offer a larger, lower alternate through its `ssty` feature. The OpenType path draws those alternates for primes: STIX Two Math has one for script and one for scriptscript style, IBM Plex Math one for both. A prime in a native drawing can therefore differ from the same character drawn by a text renderer.

### Measure the result, not the font

Use the result's ``RenderResult/metrics`` and ``RenderResult/viewport`` to place a drawing. Values computed from the font alone are starting points; the final position depends on the glyphs that the formula actually contains.

```swift
import SwiftMathNative

let renderer = FormulaRenderer(textFallback: .disabled)
let fonts: [MathFont] = [.kaTeXFonts, .stixTwo, .ibmPlex]
for font in fonts {
    let request = RenderRequest(tex: #"\frac{a}{b}"#, mode: .display,
                                output: .pdf(font), pointSize: 18, padding: 4)
    let result = try renderer.render(request)
    print(font, result.metrics as Any)
}
```

Compare the outputs at the same physical size per point. Treat a cropped image as a visual sample only: its edges carry neither the advance nor the baseline. For inline text use the baseline described in <doc:PlacingFormulasInText>.

### Invalidate dependent work

Key a layout cache by the exact source, the macro state, the mode, the size, the options and the font, including the identity of its resources. Keep the raster scale and colours in the key of the drawing. When two drawings differ, compare the source and the font files before the pixels.

A different font with a MATH table is not automatically a drop-in replacement. It needs character coverage, variants and assemblies for growing delimiters, and tests for the notation it is meant to draw.

The measurements in this article come from the architecture study [Inside mathematical typesetting](https://github.com/ThorFuchs/Swift-Math-Engine/blob/main/Docs/Papers/Swift-Math-Engine.pdf) (paper 1.0, PDF), taken at engine revision `9a465d1`.
