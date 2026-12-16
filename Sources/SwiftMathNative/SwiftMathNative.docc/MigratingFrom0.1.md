# Migrating from 0.1

Update code written for SwiftMath 0.1 to the names of 1.0.

## Overview

Before 1.0 the API was reviewed once and renamed where a name described how the engine was built instead of what it does. There are no deprecated aliases; the compiler names every place that needs a change. The full list is in the changelog.

### Renamed types

| 0.1 | 1.0 |
|---|---|
| `HeadlessEngine` | ``FormulaRenderer`` |
| `HeadlessRequest` | ``RenderRequest`` |
| `HeadlessResult` | ``RenderResult`` |
| `HeadlessFailure` | ``FormulaFailure`` |
| `HeadlessStage` | `FormulaFailure.Stage` |
| `HeadlessOutput` | ``OutputFormat`` |
| `HeadlessBackend` | ``MathFont`` |
| `HeadlessColor` | ``RGBAColor`` |
| `HeadlessViewport` | ``RenderViewport`` |
| `HeadlessTextFace` | ``TextFace`` |
| `HeadlessOpenTypeResources` | ``MathFontResources`` |
| `HeadlessOpenTypeFontData` | ``MathFontData`` |
| `HeadlessMode` | ``MathMode`` |
| `HeadlessBudgets` | ``EngineBudgets`` |
| `QuartzPDFArtifact` | `RenderedFormula` (Apple platforms) |

### Renamed members

- `HeadlessBackend.openType` is ``MathFont/stixTwo``.
- `HeadlessEngine(openTypeResources:)` is ``FormulaRenderer/init(fontResources:textFallback:)``.
- `HeadlessResult.backend` is ``RenderResult/font``, and `nativePDF` is `renderedFormula`.
- `Diagnostic.backend` is ``Diagnostic/component``; its cases `quartz` and `core` are `drawing` and `mathML`.
- The static `TrustPolicy.commands` is ``TrustPolicy/trustableCommands``.

### Removed from the public API

- `compilerProducer`, `rendererRevision` and `mathMLProducer` of a result: a cache keyed by the request and the engine's version stays valid until you update the package.
- `documentID` and `revision` of a request, and `SourceKey` with `SourceSpan.source`: a ``SourceSpan`` is its UTF-8 `start` and `end`.
- The initializers of ``FormulaMetrics``, ``MathRect``, ``MathPoint`` and ``Measure``: these values come from the engine.

### Command line

`swift-math render --backend` is `--font katex|stix|plex`.
