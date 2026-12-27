# SwiftMath Gallery

A SwiftUI app for macOS, iPadOS and iOS 27 that shows what SwiftMath draws: every
example of KaTeX 0.19.1's documentation and the whole notation of chemistry, live,
on the device, in Liquid Glass.

- **Home:** famous formulas (Fourier, Gauss, Schrödinger, a commutative diagram, …)
  on neutral Liquid Glass, with links to the [Swift Math Engine website](https://thorfuchs.github.io/Swift-Math-Engine/),
  [API reference](https://thorfuchs.github.io/Swift-Math-Engine/#reference) and
  [GitHub](https://github.com/ThorFuchs/Swift-Math-Engine). Open the playground,
  compare fonts, browse the example collections or inspect a formula.
- **Sidebar:** the sections of KaTeX's [Supported Functions](https://katex.org/docs/supported.html)
  page (Accents, Delimiters, Environments, …) and the A–Z [Support Table](https://katex.org/docs/support_table.html),
  each with a symbol and its number of examples.
- **Chemistry:** 78 examples of `\ce` for formulas, reactions and bonds and `\pu` for
  quantities with units, each with a sentence on what it shows. KaTeX's documentation
  has one example of each command; these come from `ReferenceCatalogue.chemistry`.
- **Examples:** each card shows the formula and its TeX source. Edit the source to
  see the change drawn a moment after you stop typing; the reset button flows out of the card's glass
  controls and restores the documented example. Hovering shows the render time.
  The card's menu opens it in the playground or the inspector, copies its TeX or
  MathML, and exports it as PDF, SVG, PNG or MathML (when you compare fonts, you
  pick the font of the file).
- **Demonstrations:** forty documented commands draw no ink by themselves: spaces
  such as `\quad`, struts and phantoms, line controls, definitions, a comment and
  `\tiny`. Their card keeps the documented source and says that it draws nothing,
  and below it a labelled demonstration draws the command in a small formula beside
  the same formula without it (a definition beside what it expands to), with each
  box outlined and a sentence on what to look for. **Try example** opens the
  demonstration in the playground; the card's own source is never replaced.
  `Demonstration.swift` holds them, keyed by the catalogue's example IDs.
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
  editing features come from `SwiftMathLanguageService` and `SwiftMathEditing`.
- **Search:** finds every example that uses a command, such as `\frac`, `cases` or `CD`.
- **Menus:** ⌘1, ⌘2 and ⌘3 choose the font, ⇧⌘E compares them, ⌘+ and ⌘− change the
  size, ⇧⌘H and ⇧⌘P open the home page and the playground, ⌥⌘I the inspector.

Formulas are drawn in the background and the most recently shown are kept, so
scrolling stays fluid and memory stays bounded. Each
render runs whole on one background task, because SwiftMath's native font owners
belong to the thread of one synchronous render.

## Download

[![Download SwiftMath Gallery 1.1.1 for Mac](https://img.shields.io/badge/Download-Gallery%201.1.1%20for%20Mac-514096?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/ThorFuchs/Swift-Math-Engine/releases/download/1.1.1/SwiftMath-Gallery-1.1.1.dmg)

Apple silicon · macOS 27 or later · Signed and notarized · [SHA-256 checksum](https://github.com/ThorFuchs/Swift-Math-Engine/releases/download/1.1.1/SwiftMath-Gallery-1.1.1.dmg.sha256)

Open the disk image, drag SwiftMath Gallery to Applications, then launch it from there. See [Releasing the Gallery](../../Docs/GALLERY-RELEASE.md) for the packaging process.

## Running it

To build it yourself you need Xcode 27; the gallery runs on macOS 27 and iOS 27,
the engine itself on macOS 15 and iOS 18. On a Mac, from the repository root:

```bash
swift run --package-path Examples/SwiftMathGallery swift-math-gallery
```

For iPad, iPhone or Mac, open `Examples/SwiftMathGallery/App/SwiftMathGallery.xcodeproj`
in Xcode, choose a destination and run. To run on a device, choose your team under
Signing & Capabilities.

The gallery depends on this repository by path, so it always draws with the
engine of the checkout it lives in. The repository's folder must keep its name,
`Swift-Math-Engine`, because the package refers to it by that name.

## Screenshots

Launched with `-GalleryScene home`, `examples`, `chemistry`, `compare`, `playground` or
`inspector`, the gallery opens on that scene, as the README's screenshots show
it (in an iPad simulator), without render times, since a simulator's say nothing
about a device. From the repository root, on a Mac with Xcode 27:

```bash
bash Examples/SwiftMathGallery/Scripts/screenshots.sh   # Docs/Images/gallery/<scene>-<light|dark>.png
```

## Layout

| Path | What it is |
| --- | --- |
| `Package.swift` | The `SwiftMathGallery` library (the whole app) and the macOS executable `swift-math-gallery`. |
| `Sources/SwiftMathGallery` | Background render store, views, export, and the editor's SwiftUI side. |
| `Tests/SwiftMathGalleryTests` | The store, the model, the editor's SwiftUI side, and every catalogue example in the three fonts: each draws by itself or has a demonstration. |
| `Sources/SwiftMathGalleryMac` | The `swift run` entry point. |
| `App/` | The multiplatform Xcode app: one `@main` file around `GalleryView`, and its icon (`AppIcon.icon`, made with Icon Composer from IBM Plex Math's integral sign). |
| `Scripts/screenshots.sh` | The README's screenshots, taken in an iPad simulator in light and dark appearance. |
| `Scripts/make-dmg.sh` | The Mac app as a disk image, signed and notarized when signing credentials are set. |

The editing logic without SwiftUI (underlines, colours, accepting suggestions,
UTF-16 offsets) is the engine's `SwiftMathEditing` product, and the catalogue of
documented examples is `SwiftMathReference`; both build and are tested on macOS
15, iOS 18 and Linux with the engine's own tests. The catalogue comes from
`Tools/Coverage/corpus.jsonl`, which holds every example on KaTeX's two pinned
documentation pages that KaTeX accepts. After the corpus changes, run:

```bash
python3 Tools/Reference/make_catalogue.py
```

## Gallery identity

The app icon and Home use the Greek small letter pi (U+03C0) from the bundled STIX Two Math, optically adjusted for small sizes. [STIX license](../../Sources/SwiftMathOpenTypeResources/Resources/STIX-OFL.txt)
