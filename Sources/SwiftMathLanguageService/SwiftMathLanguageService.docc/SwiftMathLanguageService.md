# ``SwiftMathLanguageService``

Editor support for KaTeX formulas: diagnostics, completion, signature help, hover and semantic tokens.

## Overview

`SwiftMathLanguageService` gives a code editor or a language server what it needs to help someone write a formula. It runs in-process on macOS, iOS and Linux, with no other process, network or JavaScript.

- **Diagnostics** come from SwiftMath's own parser, the one that renders, so an editor marks exactly what will fail to render, with KaTeX's message. A command KaTeX's support table lists as unsupported also gets the table's advice, such as the command to use instead.
- **Completion, signature help and hover** come from KaTeX 0.19.1's own tables: every command with its arguments, the character of each symbol, and the example and section of KaTeX's documentation. Completion ranks commands by how often the documentation uses them, offers only what KaTeX allows in text mode inside `\text{…}`, and suggests the open environment first after `\end{`. The macros of the service's render options join them: completion suggests them first, hover shows their replacement text, and signature help counts their arguments.
- **Tokens and structure** come from a forgiving pass that follows KaTeX's lexer: it classifies commands, symbols, operators, environment names, text and comments for semantic highlighting, and pairs braces, `\left` with `\right`, and `\begin` with `\end`, even while a formula is half typed.

```swift
import SwiftMathLanguageService

let service = MathLanguageService()
let source = #"\frac{a}{\sqr"#

service.diagnostics(in: source)                      // the unclosed brace
service.completions(in: source, at: 13)?.suggestions  // \sqrt first, with a snippet
service.signatureHelp(in: source, at: 9)              // \frac, second argument
```

Offsets and ranges count UTF-16 code units, as `NSRange`, text views and the Language Server Protocol do. The source is one formula without math delimiters such as `$`.

The KaTeX language server, [Swift-Math-LSP](https://github.com/ThorFuchs/Swift-Math-LSP), serves this module to any editor that speaks the Language Server Protocol.

## Topics

### Essentials

- ``MathLanguageService``
- <doc:FormulasInADocument>

### Diagnostics

- ``MathLanguageService/Problem``
- ``RenderOptions``
- ``TrustPolicy``
- ``MathMode``

### Completion and signatures

- ``MathLanguageService/Completion``
- ``MathLanguageService/Suggestion``
- ``MathLanguageService/SignatureHelp``

### Hover and the command table

- ``MathLanguageService/HoverInfo``
- ``MathLanguageService/Command``
- ``MathLanguageService/Environment``

### Tokens and structure

- ``MathLanguageService/Token``
- ``MathLanguageService/DelimiterPair``
- ``MathLanguageService/EnvironmentRange``

### Shared with the renderers

- ``Diagnostic``
- ``SourceSpan``
- ``EngineBudgets``
- ``FormulaFailure``
- ``FormulaMetrics``
- ``MathRect``
- ``MathPoint``
- ``Measure``
- ``DrawingPoints``
- ``DrawingPointUnit``
- ``MathUnit``
