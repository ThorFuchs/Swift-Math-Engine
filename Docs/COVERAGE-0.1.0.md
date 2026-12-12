# KaTeX coverage at 0.1.0 (2026-12-09)

This run measures which KaTeX 0.19.1 commands the engine accepts and turns into Presentation MathML, compared with the donor repository `ThorFuchs/RhoeMath` (`main` at `591a174`).

## Result in brief

- **Nothing was lost in the migration.** The engine sources and resources are the donor's, file for file. The only differences are the module names, `public` → `package`, the SHA-256 adapter for Linux, and the new `MathMLEngine` and latest route. The donor's other branches add no source changes. So the donor could do exactly what the internal routes here can do.
- **The public `latest` profile loses a little against the internal routes.** 36 command surfaces and 14 documentation examples work only on the inline text routes (V3/V4), which `latest` does not include. Six array fixtures with row spacing work only on other internal routes.
- **The real gaps are in the engine itself, inherited from the donor.** Measured against every command surface that KaTeX registers, `latest` covers 63 %. Measured against the examples in KaTeX's own documentation, it covers 64 %. Math symbols are almost complete. Text-mode symbols, KaTeX's macro library, colour, spacing and extensible arrows are largely missing.

## Method

1. **Universe.** The donor's pinned KaTeX 0.19.1 census (`Specs/RC1/S0`) lists 2,949 surfaces: 1,488 math symbols, 750 text symbols, 339 macros, 312 functions, 33 environments, 14 settings, 12 grammar entries and one extension. Settings and the extension are not commands and are left out.
2. **Inputs.**
   - Every code example from KaTeX's `docs/support_table.md` and `docs/supported.md`: 1,387 examples, 1,245 of which KaTeX accepts.
   - The 234 fixtures of this repository's fixture catalogue: 217 accepted.
   - For every surface, generated probes, for example `\cmd{x}`, `\text{…}` or `\begin{env}a&b\\c&d\end{env}`. A probe counts only if it contains the surface's own spelling.
3. **Reference.** KaTeX 0.19.1 from the donor (`ThirdParty/KaTeX-0.19.1/Distribution/katex.js`), with `throwOnError: true, strict: 'ignore', trust: false, maxExpand: 1000` in inline and display mode. Only inputs that KaTeX accepts enter the measurement. A probe for 2,918 of the 2,934 command surfaces is accepted. The 16 without one are listed below.
4. **Engine.** Every accepted input, in each accepted mode, goes through every internal source route:
   - the standard math route
   - all 22 macro selections, including `sharedV1` to `sharedV15`
   - the four inline text selections

   Each compiled result is then exported to Presentation MathML.
5. **Status per item.** The best result over its probes and modes counts.
   - `latest`: the public profile compiles it and exports MathML.
   - `internal-only`: only another internal route exports MathML.
   - `no-mathml`: some route compiles it, but no route exports MathML.
   - `rejected`: no route compiles it.

Six structural tokens cannot be isolated by generic probes: `\\`, `\begin`, `\end`, `\right`, `\hline` and `\hdashline`. Each was checked with the probe recorded in the data.

Native layout and drawing (PDF, PNG) were not measured. The run used Linux. Native coverage needs a macOS run of the same inputs.

## Results

### Command surfaces

| Namespace | Surfaces | latest | internal-only | no-mathml | rejected |
| --- | ---: | ---: | ---: | ---: | ---: |
| Math symbols | 1,488 | 1,465 (98 %) | 0 | 0 | 23 |
| Functions | 304 | 187 (62 %) | 13 | 0 | 104 |
| Macros | 333 | 69 (21 %) | 0 | 4 | 260 |
| Text symbols | 750 | 82 (11 %) | 23 | 0 | 645 |
| Environments | 32 | 26 (81 %) | 0 | 0 | 6 |
| Grammar | 11 | 9 | 0 | 1 | 1 |
| **Total** | **2,918** | **1,838 (63 %)** | **36** | **5** | **1,039** |

### KaTeX documentation examples

Of 1,245 accepted examples: `latest` 801 (64 %), internal-only 14, no-mathml 8, rejected 422.

### Fixture catalogue

Of 217 accepted fixtures: `latest` 180 (83 %), internal-only 6, no-mathml 13, rejected 18.

## Gaps

### 1. Routes that `latest` does not use (fixable without engine work)

- **Text accents and escapes.** Accent commands inside `\text{…}` (`\'`, `` \` ``, `\^`, `\~`, `\=`, `\u`, `\.`, `\"`, `\c`, `\r`, `\H`, `\v`, `\textcircled`), the escapes `\# \& \$ \% \_ \{ \}`, and `\ `, `\space` and `\nobreakspace` in text. They compile and export only on the inline text routes V3/V4. Adding V4 (inline) as a third step of the `latest` union would close 36 surfaces and 14 documentation examples.
- **Arrays with row spacing** (`\\[2pt]`, `\\[-2pt]`) in `array`, `darray` and `Bmatrix`. The standard route compiles them, but its MathML export rejects the row distance (the structural-W26 policy). Another internal route exports them. Because `latest` does not fall back after a route has accepted the source, these six fixtures fail. A fix belongs in the export policy, not the union.

### 2. Compiles but no MathML

- Negative spaces `\!`, `\negthinspace`, `\negmedspace` and `\negthickspace`.
- Arrays with `\\[…]` spacing together with `\hline`, `||` rules or the starred matrix environments. The cause is the row-distance and repeated-rule carrier policy already named in the donor's zero-based audit.

### 3. Engine gaps (rejected on every route, inherited from the donor)

| Group | Examples |
| --- | --- |
| Factorial and punctuation | `n!`, `?`, a `%` comment, control space `a\ b` |
| Logic arrows and relations | `\iff`, `\implies`, `\impliedby`, `\not`, the colon family (`\coloneqq` and 36 more), `\ngeqq` and other negated forms, `\llbracket` |
| Dots | `\dots`, `\dotsb`, `\dotsc`, `\dotsi`, `\vdots` (as macro), `\dddot`, `\ddddot` |
| Modular arithmetic | `\bmod`, `\pmod`, `\pod`, `\mod` |
| Stacking and classes | `\overset`, `\underset`, `\stackrel`, `\mathord`, `\mathbin`, `\mathrel`, `\mathopen`, `\mathclose`, `\mathpunct`, `\mathinner`, `\pmb` |
| Extensible arrows and CD | 22 extensible arrows (`\xrightarrow`, `\xleftarrow`, …), `\begin{CD}` and its arrows |
| Boxes and cancels | `\boxed`, `\fbox`, `\colorbox`, `\fcolorbox`, `\cancel`, `\bcancel`, `\xcancel`, `\sout`, `\phase`, `\angl` |
| Colour | `\color`, `\textcolor`, and 56 named colour macros (`\red`, `\blueA`, …) |
| Spacing and boxes | `\kern`, `\mkern`, `\hskip`, `\mskip`, `\hspace`, `\phantom`, `\hphantom`, `\vphantom`, `\smash`, `\llap`, `\rlap`, `\clap`, `\mathllap`, `\mathrlap`, `\mathclap`, `\raisebox`, `\vcenter`, `\mathstrut`, `\rule` |
| Sizes and old font switches | `\tiny` to `\Huge`, `\rm`, `\sf`, `\tt`, `\bf`, `\it`, `\cal` |
| Definitions | `\newcommand`, `\renewcommand`, `\providecommand`, `\let`, `\futurelet`, `\global`, `\char` |
| Equation numbering | `\tag`, `\notag`, `\nonumber`; the environments `align`, `alignat`, `gather`, `gathered`, `equation` |
| Aliases | `\N`, `\R`, `\Z`, `\darr`, `\lang`, `\rang`, `\empty`, `\infin`, `\isin`, `\sub`, and about 40 more |
| Bra-ket and sets | `\bra`, `\ket`, `\braket`, `\Bra`, `\Ket`, `\Braket`, `\set`, `\Set` |
| Logos and misc | `\TeX`, `\LaTeX`, `\KaTeX`, `\boxed`, `\verb`, `\mathchoice`, `\relax`, `\reflectbox` |
| Trust-gated | `\href`, `\url`, `\htmlClass`, `\htmlId`, `\htmlStyle`, `\includegraphics` |
| Text-mode symbols | 645 of 750: 590 non-ASCII characters inside `\text{…}` and ASCII commands such as `\S`, `\P`, `\dag`, `\ss`, `\ae`, `\o`, `\i`, `\j`, `\textless`, `\textbackslash`, `\textdegree` |
| Math symbols | 23, among them `!`, `?`, `\origof`, `\imageof`, `Ð`, `Þ`, `þ`, the box-drawing corners and the break and space controls |

### Surfaces without a usable probe (16)

`\@char`, `\global`, `\long`, `\htmlData`, `\(`, `\)`, `$`, `\]`, `\char`, `\newcommand`, `\bgroup`, `\egroup`, `\bra@ket`, `\bra@set`, `\controlword` and the `subarray` environment. Most are internal KaTeX helpers or need inputs this generator does not build. They are not counted.

## Suggested order

1. Add the V4 inline text route to `latest` (36 surfaces, 14 documentation examples).
2. Fix the row-distance and repeated-rule MathML policy (six internal-only and about 13 no-MathML fixtures).
3. Cover high-frequency engine gaps first: `n!`, `\dots`, `\iff`/`\implies`, `\not`, `\pmod`, `\overset`/`\underset`/`\stackrel`, `\boxed`, `\color`/`\textcolor`, `\phantom`, `\xrightarrow`, `\tag` and `align`/`gather`.
4. The text-mode symbol table, then the macro library: aliases, colour names, bra-ket.
5. Repeat this run on macOS for native layout and drawing.

## Reproduction

This report was produced with the scripts in `Tools/Coverage` at commit `468c23e`, which read the census from a RhoeMath checkout and probed every internal route. Those scripts have since been replaced by the coverage gate described in [Tools/Coverage/README.md](../Tools/Coverage/README.md), which vendors the census, measures only the public profile and runs in CI. The per-item results of this report are in [Docs/Coverage/coverage-0.1.0.json](Coverage/coverage-0.1.0.json): every surface, documentation example and fixture with its status, route detail and the input that decided it.
