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

`MathView` draws its formula once, when it is created. To draw formulas ahead of time, for example on a background thread, render them with `FormulaRenderer` as PDF and show ``RenderResult/renderedFormula`` with ``RenderedFormulaView``.

This module re-exports `SwiftMathNative`. It is available on macOS and iOS.

## Topics

### Views

- ``MathView``
- ``RenderedFormulaView``
