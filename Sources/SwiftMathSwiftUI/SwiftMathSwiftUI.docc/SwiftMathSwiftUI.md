# ``SwiftMathSwiftUI``

Show TeX formulas in SwiftUI, drawn as vectors.

## Overview

``MathView`` draws a formula from its TeX source and shows it as vector graphics. It sits on the baseline of surrounding text, follows the environment's primary colour and adapts to dark mode.

```swift
import SwiftMathSwiftUI

struct Formula: View {
    var body: some View {
        VStack {
            MathView(#"E = mc^2"#)
            MathView(#"\sum_{n=1}^\infty \frac{1}{n^2} = \frac{\pi^2}{6}"#, mode: .display, pointSize: 24)
        }
    }
}
```

### Fonts and options

`MathView` draws with STIX Two unless you pass another ``MathFont``, such as `.kaTeXFonts` for KaTeX's own fonts and layout or `.ibmPlex`. Its `options` are KaTeX's ``RenderOptions``. A formula that cannot be drawn shows its source text, and ``MathView/renderingFailure`` says why.

### Drawing ahead of time

`MathView` draws its formula once, when it is created. To draw formulas ahead of time, for example on a background thread, render them with ``FormulaRenderer`` as PDF and show ``RenderResult/renderedFormula`` with ``RenderedFormulaView``:

```swift
let result = try FormulaRenderer().render(
    RenderRequest(tex: #"e^{i\pi} + 1 = 0"#, output: .pdf(.stixTwo), pointSize: 18))
if let formula = result.renderedFormula {
    RenderedFormulaView(formula, accessibilityLabel: "e to the i pi plus one equals zero")
}
```

``RenderedFormula/viewport`` gives the frame and the baseline, for placing the formula in your own layout.

This module re-exports `SwiftMathNative`. It is available on macOS and iOS. Code written for 0.1 needs two changes: `MathView(_:backend:)` takes `font:`, with `.stixTwo` for `.openType`, and `MathDisplayListView(artifact:accessibilityDescription:)` is `RenderedFormulaView(_:accessibilityLabel:tintsWithPrimary:)`.

## Topics

### Views

- ``MathView``
- ``RenderedFormulaView``

### Drawn formulas

- ``RenderedFormula``
