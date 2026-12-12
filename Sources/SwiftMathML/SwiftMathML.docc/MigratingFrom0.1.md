# Migrating from 0.1

Update code written for SwiftMath 0.1 to the names of 1.0.

## Overview

Before 1.0 the API was reviewed once. There are no deprecated aliases; the compiler names every place that needs a change. The full list, with the native rendering API, is in the changelog.

- The product and module `SwiftMathStructural` is `SwiftMathML`. Change the product in your `Package.swift` and the `import`.
- `Diagnostic.backend` is ``Diagnostic/component``, of type `Diagnostic.Component`; its case `core` is `mathML`.
- The static `TrustPolicy.commands`, the set of commands that need trust, is ``TrustPolicy/trustableCommands``. The instance property ``TrustPolicy/commands`` is unchanged.
- `SourceKey` and `SourceSpan.source` are no longer public: a ``SourceSpan`` is its UTF-8 `start` and `end`.
- The initializers of ``FormulaMetrics``, ``MathRect``, ``MathPoint`` and ``Measure`` are no longer public: these values come from the engine.
