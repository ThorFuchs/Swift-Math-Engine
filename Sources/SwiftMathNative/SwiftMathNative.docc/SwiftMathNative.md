# ``SwiftMathNative``

Draw TeX formulas as SVG, PDF or PNG with KaTeX's fonts, STIX Two or IBM Plex.

## Overview

`SwiftMathNative` lays out and draws the formulas that KaTeX 0.19.1 accepts. It runs on macOS and iOS with Core Text and Quartz, and on Linux with FreeType, HarfBuzz and Cairo. Both read the same pinned fonts, which ship with the package, and draw the same layouts.

```swift
import SwiftMathNative

let request = RenderRequest(tex: #"\int_0^1 x^2\,dx = \frac{1}{3}"#, mode: .display,
                            output: .svg(.kaTeXFonts), pointSize: 24)
let result = try FormulaRenderer().render(request)
// result.data is the SVG; result.viewport says where its baseline is.
```

### Fonts

``MathFont`` chooses the fonts and the layout that goes with them:

- ``MathFont/kaTeXFonts`` uses KaTeX's own layout and fonts. Its output follows KaTeX most closely; a CI gate compares it with KaTeX itself.
- ``MathFont/stixTwo`` lays out with the OpenType MATH table of STIX Two.
- ``MathFont/ibmPlex`` uses the same OpenType layout with IBM Plex Math.

### Outputs

``OutputFormat`` picks SVG, PDF, PNG or Presentation MathML. SVG draws glyphs as paths and needs no fonts where it is shown. PDF embeds the fonts. PNG takes a scale in pixels per point, and ``RenderRequest/maxPixels`` bounds its size.

### Placing a formula in text

``RenderResult/metrics`` gives the formula's advance, ascent and descent in points, and ``RenderResult/viewport`` the frame of the output and the start of its baseline. Align that point with the baseline of the surrounding text.

### Untrusted input

Every limit of a render is in ``EngineBudgets`` and in the request: source size, macro expansions, nesting, drawing operations, point size and pixels. A render that exceeds one fails with ``RenderFailure`` instead of using more time or memory.

## Topics

### Rendering

- ``FormulaRenderer``
- ``RenderRequest``
- ``RenderResult``
- ``RenderFailure``
- ``RenderFailure.Stage``

### Output

- ``OutputFormat``
- ``MathFont``
- ``MathMode``
- ``RGBAColor``
- ``RenderViewport``

### Font files

- ``MathFontResources``
- ``MathFontData``
- ``TextFace``

### Limits

- ``EngineBudgets``
