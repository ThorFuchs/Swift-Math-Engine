# Contributing

Thank you for helping. Bug reports, KaTeX differences and pull requests are welcome. For a security problem, follow [SECURITY.md](SECURITY.md) instead of opening an issue.

## Reporting a bug or a KaTeX difference

The engine follows KaTeX 0.19.1. Where its output differs from KaTeX, that is a bug unless [Docs/COVERAGE-PLAN.md](Docs/COVERAGE-PLAN.md) lists the difference. Please include:

- the TeX source, the mode (inline or display) and any render options;
- the product and font (MathML, or `FormulaRenderer` with the KaTeX fonts, STIX Two or IBM Plex) and the platform;
- what you expected, ideally KaTeX's own rendering for comparison.

## Setting up

You need Swift 6.4 (see [Docs/PLATFORMS.md](Docs/PLATFORMS.md)). On Linux, the native products also need FreeType, HarfBuzz and Cairo:

```bash
apt-get install -y python3 pkg-config libfreetype-dev libharfbuzz-dev libcairo2-dev
```

The gates are Python 3 scripts without third-party packages.

## Before you open a pull request

Run the checks CI runs. Each one fails with a list of what changed:

| Check | Command | Platform |
| --- | --- | --- |
| Test suite | `bash Scripts/CI/test.sh` | Linux, macOS |
| KaTeX coverage and MathML golden corpus | `bash Tools/Coverage/run.sh` | Linux |
| Native golden corpus (FreeType) | `bash Tools/Coverage/freetype.sh` | Linux |
| Native coverage (CoreText) | `python3 Tools/Coverage/native.py` | macOS |
| KaTeX parity | `python3 Tools/Parity/parity.py` | macOS |
| Public API and its documentation comments | `python3 Tools/API/api.py` | Linux, macOS |
| DocC documentation | `bash Scripts/CI/docs.sh` | Linux, macOS |
| Swift examples of the documentation compile | `python3 Scripts/CI/doc-examples.py` | Linux, macOS |
| No unchecked trap sites | `python3 Scripts/CI/crash-sites.py` | Linux |
| Client at the platform floors | `bash Scripts/CI/platform-floor-client.sh` | Linux, macOS |
| Quick-start example runs | `cd Examples/QuickStart && swift run QuickStart` | Linux |
| SwiftMath Gallery builds and its tests pass | `swift test --package-path Examples/SwiftMathGallery` | macOS 27 |

CI runs on pull requests and on `main`, not on a branch push alone; start the workflow by hand for a branch without a pull request. The Linux checks always run. The macOS checks run only when a change touches what they check, as decided by `Scripts/CI/changed-areas.py` (`python3 Scripts/CI/changed-areas.py --diff origin/main HEAD` shows the decision). A new module that the native renderer, the SwiftUI views or the gallery uses needs nothing there, since unknown paths run everything; a new module they do not use belongs in its lists.

When a change is meant to alter what a gate records, update the record in the same pull request and explain why in its description:

- More coverage, or a deliberate change of output: `bash Tools/Coverage/run.sh --update` for MathML, `python3 Tools/Coverage/native.py --update` on macOS for the native ledgers and golden files (see [Tools/Coverage/README.md](Tools/Coverage/README.md)).
- Parity: a sample that matched KaTeX and no longer does is a regression to fix. A sample that newly matches is recorded with `python3 Tools/Parity/parity.py --update`.
- Public API: `python3 Tools/API/api.py --update` on the platform concerned, see [Docs/API/README.md](Docs/API/README.md). Removing or changing public API breaks clients.

## Guidelines

- **One grammar.** TeX goes through one parser, and features are added there, not in a parallel path ([ADR 0001](Docs/ADR-0001-ONE-GRAMMAR.md)).
- **KaTeX is the reference.** Port KaTeX's behaviour and constants, and cite the KaTeX source you followed in a comment. Code ported from KaTeX keeps its MIT notice (see [NOTICE](NOTICE)).
- **Tests.** Every bug fix gets a test that failed before it. Test inputs go to `Tests/Fixtures`. Tests must not write into the checkout.
- **README images.** After a change that alters how the README's formulas are drawn, redraw them with `bash Scripts/Docs/showcase.sh`, and the Gallery's screenshots with `bash Examples/SwiftMathGallery/Scripts/screenshots.sh` when its look changes ([how](Docs/GALLERY-RELEASE.md)). In a `<picture>`, write each `srcset` as an absolute `https://raw.githubusercontent.com/…/main/…` address: the Swift Package Index resolves relative addresses in `src` only, so a relative `srcset` shows a broken image there.
- **Documentation.** Every public declaration has a documentation comment; a function, initializer or subscript also documents its parameters (`- Parameters:`), its result (`- Returns:`) and what it throws (`- Throws:`), which `Tools/API/api.py` checks. DocC builds without warnings. The product overviews and guides are in `Sources/<Module>/<Module>.docc`; a new guide goes in the overview's *Topics*. Every ```` ```swift ```` block in the README, the catalogs and documentation comments must compile, as the inside of a function, with its own `import` lines in the README; mark a block that cannot, such as a manifest fragment, with `<!-- doc-examples: skip -->` on the line before. Write in English, in short declarative sentences, and say what something does rather than how it is built.
- **Changelog.** Note user-visible changes under *Unreleased* in [CHANGELOG.md](CHANGELOG.md).
- **Fonts and data.** Bundled fonts are unmodified, pinned and hash-checked. Changing them needs a discussion first.

## Licence

By contributing, you agree that your contribution is licensed under the [Apache License 2.0](LICENSE), as section 5 of that licence states.
