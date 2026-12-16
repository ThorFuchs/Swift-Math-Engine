# Migrating from 0.1

Update SwiftUI code written for SwiftMath 0.1 to the names of 1.0.

## Overview

Before 1.0 the API was reviewed once. There are no deprecated aliases; the compiler names every place that needs a change. The native rendering API that this module re-exports changed too: see the migration guide of `SwiftMathNative` and the changelog.

- `MathView(_:backend:)` takes `font:`, of type ``MathFont``; `.openType` is `.stixTwo`.
- `MathDisplayListView(artifact:accessibilityDescription:)` is ``RenderedFormulaView/init(_:accessibilityLabel:tintsWithPrimary:)``. `tintsWithPrimary` defaults to true, as the short initializer of 0.1 did.
- `QuartzPDFArtifact` is ``RenderedFormula``, `QuartzCoordinates` is ``RenderedFormula/Coordinates`` and `FormulaViewport` is ``RenderedFormula/Viewport``.
- `HeadlessResult.nativePDF` is ``RenderResult/renderedFormula``.
