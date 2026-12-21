# Where browser layout begins

Separate the structure that the engine exports from the geometry that a browser computes.

## Overview

``MathMLEngine`` turns a formula into Presentation MathML. It decides the structure: which parts form a fraction, which a radical, which a table. The browser decides the geometry: which glyph variant a parenthesis gets, how much room a table cell takes, where an accent sits. Two browsers can draw the same markup differently, and both can differ from the engine's native drawing of the same formula.

### Know what the browser receives

`\frac{1}{\sqrt{x}}` becomes an `mfrac` whose second child is an `msqrt`. `\sqrt[3]{x}` becomes an `mroot`. A matrix becomes an `mtable` of `mtr` rows and `mtd` cells, wrapped in stretchy `mo` fences. ``MathMLDocument/markup`` holds this structure; ``MathMLDocument/stylesheet`` holds the CSS for the classes and spacing that the markup uses. Keep both from the same call and follow <doc:PublishingMathMLOnTheWeb> to embed them.

When a formula looks wrong in a browser, check the structure first. A missing denominator is an export problem. A different bar thickness with both children present is a question of the font and of the browser's layout.

### Compare the same font at the same scale

For a controlled comparison, load the exact STIX Two Math file that the native renderer uses and select it for the `math` element. Wait until the browser has loaded the font, then check which font actually drew the characters: a CSS declaration alone does not reveal fallback. Record the browser and its version, the viewport, the zoom and the device scale.

An 18-point native drawing corresponds to 24 CSS pixels: 96 CSS pixels per inch against 72 points per inch. A device scale of three then gives four physical pixels per point, so a screenshot and a native PNG at four pixels per point share one scale.

### Read a difference: the fenced matrix

`A=\left(\begin{matrix}a&b\\c&d\end{matrix}\right)` with STIX Two Math, at 18 points, was 13.75 points wider in Chromium than in the native drawing. The cells themselves had the same ink. Three measured steps explain the whole difference:

- **Cell padding.** The MathML Core user-agent stylesheet pads every `mtd` by 0.4 em on each side. KaTeX, and the native drawing, put 0.5 em on each side of a column boundary and nothing next to the fences. Applied as CSS to the browser, KaTeX's spacing made the column gaps match.
- **Fence width.** MathML Core gives a stretched parenthesis the largest advance of all its variants. Chromium reserves that width and centres the drawn glyph in it.
- **Variant.** The engine chose the next larger parenthesis variant than the browser, which made the native matrix 0.75 points wider and 4.25 points taller.

Firefox and Safari follow other rules. Firefox accepts a parenthesis that covers 90.1 % of the content, as plain TeX does, and pads cells only between columns. Safari takes the first variant that covers the content, at its own advance, and pads every cell by 0.5 ex. The same markup is therefore narrower in Safari than in Chromium.

A rule in a host stylesheet changes such a result. Test it with your own browsers and content, since it applies to every table that it matches.

### Expect glyph substitutions to vary

STIX Two Math registers its script-style variants, such as the smaller prime alternates, only for the `math` script. In the Chromium build that was tested, a prime in a superscript was drawn with the ordinary glyph at script size, smaller and higher than in the native drawing; Firefox drew the script-style alternate.

Keep a selectable source or an accessible alternative next to any raster comparison that you publish.

The measurements in this article come from the architecture study [Inside mathematical typesetting](https://github.com/ThorFuchs/Swift-Math-Engine/blob/main/Docs/Papers/Swift-Math-Engine.pdf) (paper 1.0, PDF), taken at engine revision `9a465d1` with Chromium 156, Firefox 162 and Safari 27.3.
