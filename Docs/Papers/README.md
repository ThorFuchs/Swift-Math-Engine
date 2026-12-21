# Inside mathematical typesetting

An architecture study of Swift Math Engine: how a KaTeX-compatible formula becomes a drawing laid out with OpenType MATH data, browser-rendered MathML or an editable equation in another format.

- **Download:** [Swift-Math-Engine.pdf](Swift-Math-Engine.pdf), two columns, 13 pages (the main edition) · [Swift-Math-Engine-single-column.pdf](Swift-Math-Engine-single-column.pdf), one column, 22 pages, same content
- **Version:** paper 1.0, 21 December 2026
- **Author:** Dr. Thorsten Fuchs
- **Licence:** Apache License 2.0, like the rest of this repository. The banner and wordmark are the project's identity ([Docs/Identity](../Identity)).

## What it measures

The study renders six display formulas in five configurations at one scale: KaTeX 0.19.1 itself, the engine's native drawing with the KaTeX fonts, STIX Two Math and IBM Plex Math, and the engine's MathML in a browser. It explains the differences it finds from the fonts' MATH tables, KaTeX's source and the browsers' layout rules, and tests one ordinary and one boundary case for each editable export format.

Every measurement belongs to engine revision [`9a465d1`](https://github.com/ThorFuchs/Swift-Math-Engine/tree/9a465d1c915e8fb1db3e41c11f0728a6a1474164), the CLI of which reports `swift-math 1.0.1`. Between release 1.0.1 and that revision no layout, font or resource source changed. Later releases can differ; the numbers are not updated for them.

## Where it was tested

| Environment | Version |
| --- | --- |
| Native CLI | Linux x86-64, Swift 6.4.2; repeated on macOS 27.3 |
| Chromium | 156.0.8078.79 for the plates, Chrome for Testing 158.0.8127.88 for the later probes |
| Firefox | 162.0.1, Linux |
| WebKit | 26.5 through Playwright, macOS 27.3 |
| Safari | 27.3 on macOS 27.3 |
| Mobile Safari | iOS 27.2 Simulator |
| SwiftUI | `MathView` through `ImageRenderer`, macOS 27.3 |
| LibreOffice | 24.2.7, opening the ODF and Office Math exports |

Not tested: Safari on a physical iPhone or iPad, Microsoft Word, assistive technology. The study does not claim complete LaTeX compatibility, pixel-identical browser output or lossless conversion of every formula.

## Related documentation

- [How math fonts shape layout](../../Sources/SwiftMathNative/SwiftMathNative.docc/HowMathFontsShapeLayout.md) (`SwiftMathNative`)
- [Where browser layout begins](../../Sources/SwiftMathML/SwiftMathML.docc/WhereBrowserLayoutBegins.md) (`SwiftMathML`)
- [Preserving editable math](../../Sources/SwiftMathTypst/SwiftMathTypst.docc/PreservingEditableMath.md) (`SwiftMathTypst`)
