# SwiftMath Gallery

A SwiftUI app for macOS, iPadOS and iOS 27 that shows what SwiftMath draws: every
example of KaTeX 0.19.1's documentation, live, on the device, in Liquid Glass.

- **Home:** famous formulas (Fourier, Gauss, Schrödinger, a commutative diagram, …)
  on a glass panel over a slowly moving mesh gradient, what the gallery covers, and
  interactive glass tiles into the playground, the font comparison, both
  documentation pages and the inspector.
- **Sidebar:** the sections of KaTeX's [Supported Functions](https://katex.org/docs/supported.html)
  page (Accents, Delimiters, Environments, …) and the A–Z [Support Table](https://katex.org/docs/support_table.html),
  each with a symbol and its number of examples.
- **Examples:** each card shows the formula and its TeX source. Edit the source to
  see the change drawn a moment after you stop typing; the reset button flows out of the card's glass
  controls and restores the documented example. Hovering shows the render time.
  The card's menu opens it in the playground or the inspector, copies its TeX or
  MathML, and exports it as PDF, SVG, PNG or MathML (when you compare fonts, you
  pick the font of the file).
- **Fonts:** the toolbar's glass groups choose the KaTeX fonts, STIX Two or IBM Plex,
  or **Compare fonts** draws every formula with all three side by side; the size
  menu sets the formula size. A parse error is the same in every font, so it is
  shown once.
- **Inspector:** pick a formula with its ruler button and the inspector shows its
  width, height, depth and math axis in each font, at the size it is drawn, how
  long each took to draw, and its MathML.
- **Playground:** start from a preset or write your own formula in a LaTeX code
  editor ([Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight)'s
  `CodeEditor`) that closes and matches brackets and colours each command by what
  it is in KaTeX. As you type, it suggests KaTeX's commands and environments,
  shows the arguments of the command you are in, and underlines what KaTeX would
  reject, with the problems listed once below the editor; click one to select it.
  The formula is drawn in display or inline style, in every font you compare. The
  editing features come from `SwiftMathLanguageService`.
- **Search:** finds every example that uses a command, such as `\frac`, `cases` or `CD`.
- **Menus:** ⌘1, ⌘2 and ⌘3 choose the font, ⇧⌘E compares them, ⌘+ and ⌘− change the
  size, ⇧⌘H and ⇧⌘P open the home page and the playground, ⌥⌘I the inspector.

Formulas are drawn in the background and the most recently shown are kept, so
scrolling stays fluid and memory stays bounded. Each
render runs whole on one background task, because SwiftMath's native font owners
belong to the thread of one synchronous render.

## Running it

The gallery needs macOS 27 or iOS 27 and Xcode 27; the engine itself still runs on
macOS 15 and iOS 18. On a Mac, from the repository root:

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
| `Sources/SwiftMathGallery` | Catalogue, background render store, views, export, and the editor's SwiftUI side. |
| `Tests/SwiftMathGalleryTests` | The store, the model and the editor's SwiftUI side. |
| `Editing/` | The playground's editing logic without SwiftUI: underlines, colours, accepting suggestions, UTF-16 offsets. It builds on macOS 15, iOS 18 and Linux, so `swift test --package-path Examples/SwiftMathGallery/Editing` runs anywhere. |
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
