# Writing chemical formulas and quantities

Set chemical formulas and reactions with `\ce`, and numbers with their units with `\pu`.

## Overview

Both commands are part of the grammar of every engine: MathML, the native drawings, Typst, Office Math, OpenDocument and the editor support. There is nothing to import or to switch on. The notation is that of mhchem, the extension that comes with KaTeX 0.19.1.

```swift
import SwiftMathML

let reaction = #"\ce{SO4^2- + Ba^2+ -> BaSO4 v}"#
let document = try MathMLEngine().render(reaction, mode: .display)
print(document.markup)
```

The products that draw or export take the same source, and the commands stand anywhere in math, also beside other TeX: `c(\ce{H3O+}) = \pu{e-7 mol L-1}`.

### Formulas

| Input | Meaning |
| --- | --- |
| `\ce{H2O}` | a number after an element or a bracket is a subscript |
| `\ce{SO4^2-}`, `\ce{Na+}` | a charge; `^` ends at the next space |
| `\ce{2 H2O}`, `\ce{1/2 H2O}` | an amount |
| `\ce{^{227}_{90}Th+}` | mass and atomic number of an isotope |
| `\ce{Fe^{II}Fe^{III}2O4}` | oxidation states |
| `\ce{KCr(SO4)2*12H2O}` | an addition compound |
| `\ce{NO_x}`, `\ce{$n$ H2O}` | a variable; `$…$` is any TeX math |

### Reactions

| Input | Meaning |
| --- | --- |
| `->`, `<-`, `<->` | arrows to the right, to the left and in both directions |
| `<-->`, `<=>` | two opposite arrows, and an equilibrium |
| `<=>>`, `<<=>` | an equilibrium that lies on one side |
| `->[H2O][\Delta]` | what stands above and below the arrow |
| `v`, `^` between spaces | a precipitate and an escaping gas |
| `\ce{H2(aq)}` | a state of matter |

### Bonds

`-`, `=` and `#` between two elements are single, double and triple bonds. `\bond` names the others: `\bond{~}`, `\bond{~-}`, `\bond{~=}`, `\bond{...}`, `\bond{->}`.

### Quantities and units

| Input | Meaning |
| --- | --- |
| `\pu{123 kJ}` | a number and its unit, upright |
| `\pu{1.2 m s^-1}`, `\pu{4.2 J*K-1}` | a compound unit, with a thin space or a dot |
| `\pu{123 kJ/mol}`, `\pu{123 kJ//mol}` | a slash, and a fraction |
| `\pu{1.2e3 kJ}`, `\pu{1.2E3 kJ}` | a power of ten, with a dot or a times sign |
| `\pu{123 +- 4 J}`, `\pu{1.2(3) kJ}` | an uncertainty |

`ReferenceCatalogue.chemistry` in `SwiftMathReference` holds an explained example of every form, for a reference in your app. The documentation site shows them with their drawings under [Chemistry](https://thorfuchs.github.io/Swift-Math-Engine/chemistry/).

### Own definitions and limits

A formula that defines `\ce` or `\pu` itself, or gets them from ``RenderOptions/macros``, keeps its own definition.

mhchem aligns some scripts with invisible boxes. Typst, Office Math and OpenDocument have no counterpart to them, so a result with such a script reports an approximation. Forms that newer versions of mhchem have for LaTeX and MathJax, and KaTeX's version does not, are errors or read as KaTeX reads them.
