# Formulas in a document

Serve the formulas of a Markdown or LaTeX document from a language server or an editor, with positions in the document's terms.

## Overview

``MathLanguageService`` works on one formula at a time, without its math delimiters, and counts offsets in UTF-16 code units from the formula's start. A document holds many formulas between `$` or `$$`, and an editor or the Language Server Protocol counts lines and UTF-16 characters from the document's start. A host connects the two in three steps: find the formulas, ask the service about the one under the cursor, and shift the answer back into the document.

### Find the formula and shift positions

Keep, for each formula, the UTF-16 offset in the document where its source starts, after the opening delimiter. A document position becomes a formula offset by subtracting that start, and every range the service returns becomes a document range by adding it.

```swift
import SwiftMathLanguageService

/// A formula of a document: its source and where the source starts, in UTF-16 code units.
struct EmbeddedFormula {
    let source: String
    let start: Int
    let display: Bool
}

let document = #"Euler: $e^{i\pi} + 1 = 0$, and $$\frac{a}{b$$"#
let formula = EmbeddedFormula(source: #"\frac{a}{b"#, start: 33, display: true)

let service = MathLanguageService(mode: formula.display ? .display : .inline)
for problem in service.diagnostics(in: formula.source) {
    let range = (problem.range.lowerBound + formula.start)..<(problem.range.upperBound + formula.start)
    print("\(range): \(problem.message)")   // 41..<42: Unterminated math argument; expected }
}
```

Use one service per formula style, with the document's render options, so that diagnostics, completion and hover know the document's macros and trust policy.

### Diagnostics

``MathLanguageService/diagnostics(in:)`` runs the parser that renders, so a formula with no problems renders. It reports at most one error, because parsing stops there, as in KaTeX. ``MathLanguageService/Problem/severity`` maps to the protocol's error, warning and information; ``MathLanguageService/Problem/code`` is the engine's code, such as `invalidSyntax` or `unsupportedFeature`, for the diagnostic's `code` field.

### Completion

Ask for completions when the person types a letter after a backslash, or after `\begin{` and `\end{`. ``MathLanguageService/Completion/range`` is the text the suggestions replace, backslash included. Each ``MathLanguageService/Suggestion`` comes in two forms:

- ``MathLanguageService/Suggestion/snippet`` is a Language Server Protocol snippet with tab stops for the arguments, such as `\\frac{$1}{$2}$0`. Send it with the insert text format `Snippet` to clients that support snippets.
- ``MathLanguageService/Suggestion/insertText`` is plain text, such as `\frac{}{}`, and ``MathLanguageService/Suggestion/cursorOffset`` is where the cursor goes in it: inside the first argument.

Suggestions come ranked by how often KaTeX's documentation uses them; keep their order as the protocol's `sortText`.

### Signature help, hover and highlighting

``MathLanguageService/signatureHelp(in:at:)`` returns the command whose argument holds the cursor, a label such as `\frac{#1}{#2}`, the UTF-16 ranges of its parameters in the label and the active one. ``MathLanguageService/hover(in:at:)`` returns Markdown for the command or environment under the cursor, with KaTeX's example and the section of its documentation.

``MathLanguageService/tokens(in:)`` classifies every token for semantic highlighting, and ``MathLanguageService/delimiterPairs(in:)`` and ``MathLanguageService/environments(in:)`` pair braces, `\left` with `\right` and `\begin` with `\end`, even in a formula that is half typed. Encode them as the protocol's semantic tokens, folding ranges or document highlights.

### Lines and characters

The protocol's positions are a line and a UTF-16 character in that line, unless client and server agree on another encoding. Convert a document offset to such a position by counting the line breaks before it, and back by summing the UTF-16 lengths of the lines before the position's line. Because the service already counts UTF-16 code units, no other conversion is needed, even for formulas with emoji or other characters outside the Basic Multilingual Plane.

[Swift-Math-LSP](https://github.com/ThorFuchs/Swift-Math-LSP) is a KaTeX language server built on this module.
