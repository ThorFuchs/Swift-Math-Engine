# Generalized fractions, accents and decorations

The first bounded SM05.5 increment adds the pinned `\fbox` text-mode box in both math and text contexts. It uses the existing authenticated text owner, shared box geometry and display list. Its unfilled border uses the inherited foreground, so a consumer's default color and enclosing source color remain distinct. Presentation MathML emits `menclose notation="box"`; MathML Core retains its explicit box refusal.

Caller-defined macros may produce or shadow `\fbox`, and the actual command, argument and expansion identities remain in the macro trace. This increment does not claim complete fraction, accent or decoration coverage. Other reference enclosures, including cancellation and phase marks, remain separate work.
