# ``SwiftMathReference``

The examples of KaTeX's documentation and of chemical notation, for an in-app reference.

## Overview

`SwiftMathReference` holds every example of KaTeX 0.19.1's Supported Functions page and Support Table that KaTeX accepts, filed under the pages' headings. An app shows them as a reference that renders live, or finds the examples that use the command under the cursor.

```swift
import SwiftMathReference

let catalogue = ReferenceCatalogue.katexDocumentation
catalogue.exampleCount                  // every documented example
catalogue.examples(using: #"\frac"#)    // the examples with \frac, not \fracture
catalogue.examples(using: "cases")      // the examples with \begin{cases}
```

``ReferenceCatalogue/chemistry`` is a second catalogue: every form of `\ce` for chemical formulas and `\pu` for quantities, each with a sentence on what it shows.

A catalogue is data only; it has no UI dependency and builds on macOS, iOS and Linux. `Tools/Reference/make_catalogue.py` rebuilds KaTeX's from the coverage corpus; the chemistry examples are written by hand in `Resources/chemistry.json`.

## Topics

### Essentials

- <doc:BuildingAnInAppReference>
- ``ReferenceCatalogue``
- ``ReferenceExample``

### Pages, sections and groups

- ``ReferenceCatalogue/Page``
- ``ReferenceCatalogue/Section``
- ``ReferenceCatalogue/Group``
- ``ReferenceCatalogue/Example``
