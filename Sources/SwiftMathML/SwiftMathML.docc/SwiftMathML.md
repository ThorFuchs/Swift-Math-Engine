# ``SwiftMathML``

Convert TeX to Presentation MathML, as KaTeX 0.19.1 does, on every platform.

## Overview

`SwiftMathML` is the portable entry point of Swift Math Engine. It parses the TeX that KaTeX accepts, with KaTeX's macros, environments and render options, and writes Presentation MathML with the stylesheet the markup needs. It runs on macOS, iOS and Linux and draws nothing, so it needs no fonts.

```swift
import SwiftMathML

var html = "<p>The function</p>\n"
let document = try MathMLEngine().render(#"x^2 + \frac{1}{\sqrt{x}}"#, mode: .display)
html += document.markup               // <math …>…</math>
let css = document.stylesheet         // the same for every formula of a release
```

To draw formulas as SVG, PDF or PNG, use `SwiftMathNative`; to show them in SwiftUI, use `SwiftMathSwiftUI`.

### Options and errors

``RenderOptions`` holds KaTeX's render options: macros, `throwOnError` and `errorColor`, `trust`, `maxSize`, `maxExpand` and the others. By default a formula that does not parse throws ``FormulaFailure``. With `throwOnError` set to false it renders as its source text in the error colour, and its errors are in ``MathMLDocument/diagnostics``.

There is no `strict` option. KaTeX's non-strict constructs that SwiftMath implements, such as a trailing `%` comment, are accepted without a warning, as with KaTeX's `strict: "ignore"`. Unicode input is read as KaTeX reads it, without its warnings: `x²` is `x^{2}`, and an accented letter such as `é` outside `\text` is `\acute{e}`.

``EngineBudgets`` bounds the work of one render, so that formulas from untrusted sources cannot exhaust time or memory. The defaults suit such input.

### Sharing definitions between formulas

A formula's global definitions, such as `\gdef`, come back in ``MathMLDocument/macros``. Pass them as the next formula's `macros` to share definitions across a document, as KaTeX does with its `macros` object.

## Topics

### Essentials

- <doc:PublishingMathMLOnTheWeb>
- <doc:WritingChemicalFormulas>
- <doc:MigratingFrom0.1>

### Architecture

- <doc:WhereBrowserLayoutBegins>

### Rendering

- ``MathMLEngine``
- ``MathMLDocument``
- ``FormulaFailure``
- ``MathMode``

### Options

- ``RenderOptions``
- ``TrustPolicy``
- ``EngineBudgets``

### Diagnostics

- ``Diagnostic``
- ``SourceSpan``

### Measurements

Shared with `SwiftMathNative`, whose drawn results carry metrics.

- ``FormulaMetrics``
- ``MathRect``
- ``MathPoint``
- ``Measure``
- ``DrawingPoints``
- ``DrawingPointUnit``
- ``MathUnit``
