# Generalized fractions, accents and decorations

`\fbox` uses the existing authenticated text owner, shared box geometry and display list. Its unfilled border uses inherited foreground paint. Presentation MathML emits `menclose notation="box"`; MathML Core retains its explicit box refusal.

The macro-aware compiler accepts `\cancel`, `\bcancel`, `\xcancel` and `\sout`. The cancellation marks use shared 0.046em vector strokes and the pinned single-character versus composite viewport rules; their ink may overhang while the original logical advance and baseline remain. Strikeout uses the selected profile's x-height and the reference 0.08em painted line, with a separate logical strut for short content. Source-defined and consumer foreground colors flow through the common display-list paint contract. Presentation MathML uses the corresponding `menclose` notation; MathML Core retains an explicit enclosure refusal.

Grouped text accents now handle an argument whose single caller-macro token expands to an initial nested math transition or selected text presentation command. Original command, argument and expansion identities remain authenticated.

This increment does not claim complete fraction, accent or decoration coverage. The pinned STIX horizontal construction for `\overrightarrow{x+y}` has an active connector below the minimum overlap. The current macro-aware profile uses the existing pinned vector recipe for this and three related arrow constructions; historical W26 retains its original refusal. Phase marks and `\angl` use shared enclosure geometry. The public Apple physical facade preserves unsupported-layout classification and separate resource diagnostics. Set `MathCompileOptions.warnMathModeSout` to expose the optional nonfatal math-mode `\sout` warning in `CompiledMath.diagnostics`; text-mode strikeout does not produce it. See [product status](PRODUCT-STATUS.md) for the current boundaries.

A composite `\genfrac` delimiter containing a known mathematical function still requires the full metadata argument parser and receives an `unsupportedFeature` diagnostic.
