# Building a formula editor

Underline problems, colour the formula, complete commands and show signatures in your own text view.

## Overview

A formula editor asks ``FormulaEditing`` the same few questions after every edit and converts the answers to its text view's types. The answers count UTF-16 code units, so an `NSRange` built from them fits `NSTextStorage`, `UITextView` and `NSTextView` directly.

### Create one editing value per formula style

``FormulaEditing/init(display:options:)`` takes the style the formula is drawn in and the render options it is drawn with, so that the editor reports exactly what will not render. It is a value without state; keep one and replace it when the style or the options change.

### Underline problems and colour the formula

After each edit, ask for the problems and the semantic colours. ``FormulaEditing/underlines(_:)`` turns problems into ranges, severities and KaTeX's messages; ``FormulaEditing/highlights(in:)`` gives highlight.js scopes, so a theme of your text view's grammar can colour them.

```swift
import AppKit
import SwiftMathEditing

let colours: [String: NSColor] = [
    "title.function": .systemBlue, "variable.constant": .systemPurple, "operator": .systemTeal,
    "title.class": .systemBrown, "deletion": .systemRed, "string": .systemGreen, "comment": .systemGray,
]

func refresh(_ storage: NSTextStorage, with editing: FormulaEditing) {
    let source = storage.string
    let whole = NSRange(location: 0, length: storage.length)
    storage.beginEditing()
    storage.removeAttribute(.underlineStyle, range: whole)
    storage.removeAttribute(.toolTip, range: whole)
    storage.addAttribute(.foregroundColor, value: NSColor.textColor, range: whole)
    for highlight in editing.highlights(in: source) {
        if let colour = colours[highlight.scope] {
            storage.addAttribute(.foregroundColor, value: colour, range: highlight.range)
        }
    }
    for underline in FormulaEditing.underlines(editing.problems(in: source)) {
        // An empty range marks a position, such as the end of an unclosed group.
        let range = underline.range.length > 0 ? underline.range
            : NSRange(location: max(0, min(underline.range.location, storage.length - 1)), length: min(1, storage.length))
        storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
        storage.addAttribute(.underlineColor, value: underline.severity == .error ? NSColor.systemRed : .systemOrange, range: range)
        storage.addAttribute(.toolTip, value: underline.message, range: range)
    }
    storage.endEditing()
}
```

Run it after each edit. The SwiftMath Gallery's playground debounces it while the person types.

### Complete commands

When the person types after a backslash, ask for completions at the cursor and show the suggestions' labels and details. When they pick one, ``FormulaEditing/accept(_:replacing:in:)`` returns the new text and where the cursor goes: inside the first argument, so that typing continues there.

```swift
import SwiftMathEditing

let editing = FormulaEditing(display: true)
var text = #"\frac{a}{\sqr"#
var cursor = text.utf16.count
if let completion = editing.completions(in: text, at: cursor), let choice = completion.suggestions.first {
    (text, cursor) = FormulaEditing.accept(choice, replacing: completion.range, in: text)
    // text is \frac{a}{\sqrt{}, and the cursor is between the last braces.
}
```

A text view that supports Language Server Protocol snippets can insert ``MathLanguageService/Suggestion/snippet`` instead, with tab stops for every argument.

### Show the signature

While the cursor is in a command's argument, ``FormulaEditing/signature(in:at:)`` names the command, and ``FormulaEditing/activeParameter(of:)`` is the range of the current argument in its label, to set in bold: in `\frac{a}{|}` the label is `\frac{#1}{#2}` and the second parameter is active.

### Convert offsets

Swift strings index by characters, text views by UTF-16 code units. ``FormulaEditing/offset(of:in:)``, ``FormulaEditing/index(at:in:)`` and ``FormulaEditing/indices(of:in:)`` convert between the two, and clamp offsets that fall outside the text or inside a character, so that a stale range does not trap.
