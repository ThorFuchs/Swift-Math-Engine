# Text and mathematical alphabets: development inventory

The reference for this inventory is KaTeX 0.19.1, commit
`8000fbd4e29cca2c0cb1e88b745af3ed2f436b66`. This is a development
inventory, not an assertion of complete KaTeX compatibility.

The reference text-owner registrations are `\text`, `\textrm`, `\textsf`,
`\texttt`, `\textnormal`, `\textbf`, `\textmd`, `\textit`, `\textup`,
and `\emph`. The mathematical alphabet registrations are `\mathrm`,
`\mathit`, `\mathbf`, `\mathnormal`, `\mathsfit`, `\mathbb`, `\mathcal`,
`\mathfrak`, `\mathscr`, `\mathsf`, `\mathtt`, `\boldsymbol`, `\Bbb`,
`\bold`, `\frak`, and `\bm`. Reference font declarations `\rm`, `\sf`,
`\tt`, `\bf`, `\it`, and `\cal` have separate scoping and grammar: their
presence in the reference is not a claim that the engine supports them.

The live macro-aware text parser admits escaped `%`, `$`, `{`, `}`, `_`,
`#`, and `&`; explicit spaces `\ `, `\space`, and `\nobreakspace`; and
`\textdollar`, `\textunderscore`, `\textbraceleft`, `\textbraceright`,
`\textless`, `\textgreater`, `\textbar`, `\textasciitilde`,
`\textbackslash`, `\textasciicircum`, `\lbrack`, and `\rbrack`. Other
reference text symbols, accents and general text-mode macro behavior are not
implied by this list. Unicode availability remains dependent on the selected
pinned font and glyph coverage.

Nested inline math using `$...$` or `\(...\)` uses the existing compiler and
live authenticated macro trace. Transition delimiters retain contributor
identities; the nested math resets the surrounding math-font selection, and
text style resumes on return. Earlier historical selections retain their own
admission rules. Presentation MathML is supported; the existing Core policy
continues to refuse text-plus-math compositions it does not represent.

Roman, bold and italic math font scopes carry into text on the supported Apple
physical profiles; sans-serif, sans-serif italic and monospace scope inheritance
also use the appropriate bundled KaTeX faces in the KaTeX-compatible profile.
Other inherited font scopes remain unsupported instead of being silently
mapped to unrelated faces. An explicit nested text style takes precedence.

The current OpenType shared-text owner has four pinned STIX Two Text Roman
faces. Sans-serif and monospace text require additional supported font and
shaping contracts. On Linux, OpenType math layout is available but the shared
OpenType text owner is not; requests combining text with that profile remain
explicitly unsupported. The KaTeX-compatible profile supplies its existing
text faces on Linux. For OpenType math, styled digits under `\mathit`,
`\mathsfit`, `\mathfrak` and `\frak` currently fail rather than changing the
selected glyph identity. The public error exposes that projection failure as a
failed output whose message contains `unsupportedFeature`; it is not yet a
typed public unsupported error.

No new font resources or rendering backends were added. General text shaping,
font fallback, the full reference text-symbol and accent inventory, and broad
Core representability remain future work.
