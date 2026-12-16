# Building an in-app reference

Show KaTeX's documentation as a live reference in your app, and the examples of the command under the cursor.

## Overview

``ReferenceCatalogue/katexDocumentation`` holds the examples of KaTeX 0.19.1's Supported Functions page and its Support Table, filed under the pages' headings. Every example is one that KaTeX accepts, so every example renders with the engine.

### Browse by page and section

The catalogue has two ``ReferenceCatalogue/Page``s, each with its ``ReferenceCatalogue/Section``s and their ``ReferenceCatalogue/Group``s, in the order of KaTeX's site. ``ReferenceCatalogue/examples(page:section:)`` flattens one section into ``ReferenceExample`` values with stable identities, ready for a list:

```swift
import SwiftMathReference

let catalogue = ReferenceCatalogue.katexDocumentation
for page in catalogue.pages {
    print(page.title, page.webURL?.absoluteString ?? "")
    for (index, section) in page.sections.enumerated() {
        let examples = catalogue.examples(page: page.id, section: index)
        print("  \(section.title): \(examples.count) examples")
    }
}
```

``ReferenceExample/display`` says whether KaTeX's page shows an example in display style; render it the same way.

### Show it in SwiftUI

The catalogue is data only. An app draws each example with the product it uses for formulas, for example `SwiftMathSwiftUI`:

```swift
import SwiftUI
import SwiftMathReference
import SwiftMathSwiftUI

struct SectionView: View {
    let page: String
    let section: Int

    var body: some View {
        List(ReferenceCatalogue.katexDocumentation.examples(page: page, section: section)) { example in
            VStack(alignment: .leading, spacing: 6) {
                MathView(example.source, mode: example.display ? .display : .inline)
                Text(example.source).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
    }
}
```

### Examples of the command under the cursor

``ReferenceCatalogue/examples(using:)`` finds the examples that use a command, such as `\frac`, or an environment, such as `cases`. A command matches only as a whole name, so `\to` does not find `\top`. An editor combines it with the language service's hover to show examples beside a command's description:

```swift
import SwiftMathReference

let examples = ReferenceCatalogue.katexDocumentation.examples(using: #"\frac"#)
let sources = examples.prefix(3).map(\.source)
```

`Tools/Reference/make_catalogue.py` rebuilds the catalogue from the engine's coverage corpus when KaTeX's documentation changes.
