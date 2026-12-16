# Rendering formulas from untrusted sources

Bound the time, memory and output size of every render, and decide which commands may reach outside the formula.

## Overview

A server that draws formulas from comments, a chat app or a document importer renders input that nobody checked. Such input can be huge, nest deeply, expand a macro forever or ask for an image of millions of pixels. Every one of these limits is part of the request, so a render either finishes within them or stops with ``FormulaFailure``; it does not run on without bound.

### Keep the default budgets

``EngineBudgets`` limits the work of one render: the source size in UTF-8 bytes, the tokens, the macro expansions, the nodes of the formula tree, the nesting depth and the drawing operations. Its defaults suit untrusted input. Lower them for a tighter service, and raise them only for trusted documents.

```swift
import SwiftMathNative

let budgets = EngineBudgets(sourceBytes: 4_096, depth: 64)
let request = RenderRequest(tex: #"\sqrt{\sqrt{\sqrt{x}}}"#, output: .svg(.stixTwo), budgets: budgets)
let result = try FormulaRenderer().render(request)
```

A formula over a budget fails with a diagnostic whose code is ``Diagnostic/Code/resourceExhausted``.

### Bound the output

The request bounds what is drawn:

- ``RenderRequest/pointSize`` is at most 512 points and ``RenderRequest/padding`` at most 1,024.
- ``RenderRequest/maxPixels`` bounds a PNG; a larger image fails instead of being allocated.
- ``RenderOptions/maxSize`` caps, in ems, every length the source gives, such as `\rule{1000em}{1000em}` or a large `\kern`.
- ``RenderOptions/maxExpand`` is KaTeX's own limit on macro expansions, 1,000 by default.

### Decide what is trusted

`\href`, `\url`, `\htmlClass`, `\htmlId`, `\htmlStyle` and `\htmlData` reach outside the formula. By default ``TrustPolicy/none`` trusts none of them, as KaTeX does, and they draw their name in the error colour. ``TrustPolicy/links`` trusts links with http, https, mailto or relative URLs. `\includegraphics` is never trusted, since an image cannot be drawn. The drawn outputs show a trusted link's body; only MathML carries the link itself.

### Turn failures into a fallback

``FormulaFailure/stage`` says where a render stopped. A host shows the formula's source when the source is at fault and reports the rest:

```swift
import SwiftMathNative

func image(of tex: String) -> Data? {
    let request = RenderRequest(tex: tex, output: .png(.kaTeXFonts, pixelsPerPoint: 2), maxPixels: 4_000_000)
    do {
        return try FormulaRenderer().render(request).data
    } catch let failure as FormulaFailure where failure.stage == .source {
        // The formula does not parse, or exceeds a budget: show its source instead.
        return nil
    } catch {
        print("rendering failed: \(error.localizedDescription)")
        return nil
    }
}
```

With ``RenderOptions/throwOnError`` set to false, a formula that does not parse is drawn as its source text in the error colour instead, with the parser's message in ``RenderResult/diagnostics``. Requests that are out of range still throw.

### Threads

A render runs synchronously on the calling thread, and ``FormulaRenderer`` is `Sendable`. The fonts a render opens stay with its thread and are reused by later renders there, so a server keeps a few worker threads rather than starting a thread per formula. Equal requests give equal output within one version of the package, so ``RenderRequest/tex``, the request's settings and the package version together make a cache key. Text characters that the selected fonts lack, such as `\text{試}`, are drawn with an installed font, so that output also depends on the fonts installed on the machine; create the renderer with ``TextFallback/disabled`` to fail on them instead and keep every output the same everywhere.
