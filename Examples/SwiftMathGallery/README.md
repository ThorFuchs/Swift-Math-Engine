# SwiftMath Gallery

A SwiftUI app for macOS, iPadOS and iOS that shows what SwiftMath draws: every
example of KaTeX 0.19.1's documentation, live, on the device.

- **Sidebar:** the sections of KaTeX's [Supported Functions](https://katex.org/docs/supported.html)
  page (Accents, Delimiters, Environments, …) and the A–Z [Support Table](https://katex.org/docs/support_table.html),
  each with its number of examples, and a **Playground** at the top.
- **Examples:** each card shows the formula and its TeX source. Edit the source to
  see the change drawn at once; the reset button restores the documented example.
  The card's menu opens it in the playground, copies its TeX or MathML, and exports
  it as PDF, SVG, PNG or MathML.
- **Engines:** the toolbar chooses the KaTeX fonts, STIX Two or IBM Plex, or
  **Compare engines** draws every formula with all three side by side.
  The size menu sets the formula size.
- **Search:** finds every example that uses a command, such as `\frac`, `cases` or `CD`.
- **Playground:** write a formula and it is drawn as you type, in display or inline
  style, with its MathML below.

Formulas are drawn in the background and kept, so scrolling stays fluid. Each
render runs whole on one background task, because SwiftMath's native font owners
belong to the thread of one synchronous render.

## Running it

On a Mac, from the repository root:

```bash
swift run --package-path Examples/SwiftMathGallery swift-math-gallery
```

For iPad, iPhone or Mac, open `Examples/SwiftMathGallery/App/SwiftMathGallery.xcodeproj`
in Xcode, choose a destination and run. To run on a device, choose your team under
Signing & Capabilities.

The gallery depends on this repository by path, so it always draws with the
engine of the checkout it lives in. The repository's folder must keep its name,
`Swift-Math-Engine`, because the package refers to it by that name.

## Layout

| Path | What it is |
| --- | --- |
| `Package.swift` | The `SwiftMathGallery` library (the whole app) and the macOS executable `swift-math-gallery`. |
| `Sources/SwiftMathGallery` | Catalogue, background render store, views, export. |
| `Sources/SwiftMathGallery/Resources/catalogue.json` | The documentation's examples under their headings. |
| `Sources/SwiftMathGalleryMac` | The `swift run` entry point. |
| `App/` | The multiplatform Xcode app: one `@main` file around `GalleryView`. |
| `Tools/make_catalogue.py` | Rebuilds `catalogue.json` from the coverage corpus. |

The catalogue comes from `Tools/Coverage/corpus.jsonl`, which holds every example
on KaTeX's two pinned documentation pages that KaTeX accepts. After the corpus
changes, run:

```bash
python3 Examples/SwiftMathGallery/Tools/make_catalogue.py
```
