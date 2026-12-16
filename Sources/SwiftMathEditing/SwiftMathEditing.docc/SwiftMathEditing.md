# ``SwiftMathEditing``

What a formula editor shows besides the text, ready for a text view.

## Overview

`SwiftMathEditing` turns `SwiftMathLanguageService` answers into what a text view draws and does: underlines with KaTeX's message, semantic colours as highlight.js scopes, the text and cursor after accepting a suggestion, and the active argument of a signature. It has no UI dependency, so it builds and is tested on macOS, iOS and Linux; an app converts its values to its own text view's types.

```swift
import SwiftMathEditing

let editing = FormulaEditing(mode: .display)
let source = #"\frac{a}{\sqr"#
let underlines = FormulaEditing.underlines(editing.problems(in: source))
if let completion = editing.completions(in: source, at: 13), let first = completion.suggestions.first {
    let (text, cursor) = FormulaEditing.accept(first, replacing: completion.range, in: source)
}
```

Every offset counts UTF-16 code units, as `NSRange` does. The SwiftMath Gallery's playground and the MathDocs app use this module.

## Topics

### Essentials

- <doc:BuildingAFormulaEditor>
- ``FormulaEditing``

### Values for the text view

- ``FormulaEditing/Underline``
- ``FormulaEditing/Highlight``

### The language service

- ``MathLanguageService``
