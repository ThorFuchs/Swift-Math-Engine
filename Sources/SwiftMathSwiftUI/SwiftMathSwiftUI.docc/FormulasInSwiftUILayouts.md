# Formulas in SwiftUI layouts

Line formulas up with text, scale them with Dynamic Type, label them for VoiceOver and keep long lists smooth.

## Overview

``MathView`` and ``RenderedFormulaView`` take the exact size of their formula and report its baseline to SwiftUI, so they behave like a piece of text in stacks and lists.

### Align with text

Both views set the `firstTextBaseline` and `lastTextBaseline` alignment guides to the formula's baseline. In an `HStack` aligned on the first text baseline, a formula sits on the line of the text beside it, even when it reaches below, as a fraction does:

```swift
import SwiftUI
import SwiftMathSwiftUI

struct AreaRow: View {
    @ScaledMetric(relativeTo: .body) private var size: Double = 17

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("The area of a circle is")
            MathView(#"\pi r^2"#, pointSize: size, accessibilityLabel: "pi r squared")
        }
    }
}
```

`@ScaledMetric` grows the formula with the person's text size, as the `Text` beside it grows. ``MathView`` draws its formula when it is created, so a new size draws it again.

### Colours and dark mode

A formula that sets no colours follows the environment's primary colour, so `.foregroundStyle` and dark mode apply to it as to text. A formula with its own colours, such as `\color{red}{x}`, keeps them, and its black parts are drawn white in dark mode.

### Accessibility

VoiceOver reads a formula as one element. Its label is the TeX source unless you pass `accessibilityLabel`; for formulas that people listen to, give a spoken form, such as "pi r squared".

### Long lists

``MathView`` draws its formula synchronously on the main actor, which is fine for a screen of formulas. For a list of hundreds, draw them ahead of time, off the main actor, and show each with ``RenderedFormulaView``:

```swift
import SwiftUI
import SwiftMathSwiftUI

struct FormulaList: View {
    let sources: [String]
    @State private var drawn: [String: RenderedFormula] = [:]

    var body: some View {
        List(sources, id: \.self) { source in
            if let formula = drawn[source] {
                RenderedFormulaView(formula, accessibilityLabel: source)
            } else {
                Text(source).foregroundStyle(.secondary)
            }
        }
        .task {
            let sources = self.sources
            drawn = await Task.detached {
                var result: [String: RenderedFormula] = [:]
                let renderer = FormulaRenderer()
                for source in sources {
                    let request = RenderRequest(tex: source, mode: .display, output: .pdf(.stixTwo), pointSize: 17)
                    result[source] = try? renderer.render(request).renderedFormula
                }
                return result
            }.value
        }
    }
}
```

A formula drawn this way is drawn once, in black, and ``RenderedFormulaView`` tints it with the primary colour. For a formula with its own colours, pass `tintsWithPrimary: false` and draw one version per appearance.

### Sizes for your own layout

``RenderedFormula/viewport`` holds the formula's frame, its baseline in that frame, and its metrics in points. Use them to place a drawn formula in a custom layout or a Core Graphics context; ``RenderedFormula/Viewport/transform(to:)`` maps the formula's coordinates to a context's.
