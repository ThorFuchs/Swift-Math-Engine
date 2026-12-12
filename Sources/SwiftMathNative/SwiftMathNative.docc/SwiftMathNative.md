# ``SwiftMathNative``

Draw TeX formulas as SVG, PDF or PNG with KaTeX's fonts, STIX Two or IBM Plex.

## Overview

`SwiftMathNative` lays out and draws the formulas that KaTeX 0.19.1 accepts. It runs on macOS and iOS with Core Text and Quartz, and on Linux with FreeType, HarfBuzz and Cairo. Both read the same pinned fonts, which ship with the package, and draw the same layouts.

```swift
import SwiftMathNative

let request = HeadlessRequest(tex: #"\int_0^1 x^2\,dx = \frac{1}{3}"#, mode: .display,
                              output: .svg(.kaTeXFonts), pointSize: 24)
let result = try HeadlessEngine().render(request)
// result.data is the SVG; result.viewport says where its baseline is.
```

### Backends

``HeadlessBackend`` chooses the layout and fonts:

- ``HeadlessBackend/kaTeXFonts`` uses KaTeX's own layout and fonts. Its output follows KaTeX most closely; a CI gate compares it with KaTeX itself.
- ``HeadlessBackend/openType`` lays out with the OpenType MATH table of STIX Two.
- ``HeadlessBackend/ibmPlex`` uses the same OpenType layout with IBM Plex Math.

### Outputs

``HeadlessOutput`` picks SVG, PDF, PNG or Presentation MathML. SVG draws glyphs as paths and needs no fonts where it is shown. PDF embeds the fonts. PNG takes a scale in pixels per point, and ``HeadlessRequest/maxPixels`` bounds its size.

### Placing a formula in text

``HeadlessResult/metrics`` gives the formula's advance, ascent and descent in points, and ``HeadlessResult/viewport`` the frame of the output and the start of its baseline. Align that point with the baseline of the surrounding text.

### Untrusted input

Every limit of a render is in ``HeadlessBudgets`` and in the request: source size, macro expansions, nesting, drawing operations, point size and pixels. A render that exceeds one fails with ``HeadlessFailure`` instead of using more time or memory.

## Topics

### Rendering

- ``HeadlessEngine``
- ``HeadlessRequest``
- ``HeadlessResult``
- ``HeadlessFailure``
- ``HeadlessStage``

### Output

- ``HeadlessOutput``
- ``HeadlessBackend``
- ``HeadlessMode``
- ``HeadlessColor``
- ``HeadlessViewport``

### Fonts

- ``HeadlessOpenTypeResources``
- ``HeadlessOpenTypeFontData``
- ``HeadlessTextFace``

### Limits

- ``HeadlessBudgets``
