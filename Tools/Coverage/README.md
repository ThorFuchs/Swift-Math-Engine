# KaTeX coverage

This directory measures how much of KaTeX 0.19.1 the public `latest` profile covers, and keeps CI from losing coverage. The plan to full coverage is in [Docs/COVERAGE-PLAN.md](../../Docs/COVERAGE-PLAN.md).

## What is measured

The corpus, `corpus.jsonl`, holds every input that KaTeX 0.19.1 with its mhchem extension accepts, from five sources:

- **Surfaces:** one or more probes for each of the 2,934 command surfaces in the [census](Census/README.md). The census lists 2,949 surfaces; the 14 render settings and `\]` are excluded (see `hand_probes.json`). Probes are generated from each surface's argument shape. A generated probe counts only if it contains the surface's spelling as a token. Surfaces that no generated probe can isolate have hand-written probes in `hand_probes.json`.
- **Documentation examples:** the documented forms of the census, and every example on KaTeX's two documentation pages ([pinned](../../ThirdParty/KaTeX-0.19.1/Docs/README.md)): code spans, `<code>` blocks and rendered `$…$` forms. 1,458 of them are accepted by KaTeX.
- **Fixtures:** the 217 distinct inputs of the fixture catalogue in `Sources/SwiftMathFixtureKit`, and of catalogues removed from it (`retired_fixtures.json`).
- **KaTeX's tests:** every input that KaTeX 0.19.1's own unit tests (`test/katex-spec.ts`) parse or build with the default settings, and every screenshot test (`test/screenshotter/ss_data.yaml`) that needs no settings: 390 inputs. Unlike the other sources, these probe commands in context, such as `\cdots` before punctuation or Unicode text.
- **Chemistry:** the arguments of `\ce` and `\pu` in [Tools/Chemistry/cases.txt](../Chemistry/README.md) that KaTeX accepts, 204 of 213.

Each case keeps the modes (inline, display) in which KaTeX accepts it. A case is covered when the public `MathMLEngine` renders it in at least one of those modes. The ledger, [Docs/Coverage/ledger.json](../../Docs/Coverage/ledger.json), records the status of every surface, example and fixture.

This measures source acceptance and MathML export. It does not compare the output with KaTeX.

The opposite direction is gated too. `rejected.jsonl` holds the inputs that KaTeX's unit tests expect it to reject, each in the modes in which KaTeX rejects it. The engine must reject them as well. The few it still accepts are listed in [Docs/Coverage/rejected-accepted.json](../../Docs/Coverage/rejected-accepted.json); `rejected.py` fails when another input is accepted, or when a listed one is rejected now.

The native renderer has its own measurement on macOS (see below). There, a case is covered for a backend when the public `FormulaRenderer` draws it as PDF with that backend. The KaTeX fonts, OpenType (STIX Two) and IBM Plex each have a ledger: [ledger-native-katex-fonts.json](../../Docs/Coverage/ledger-native-katex-fonts.json), [ledger-native-opentype.json](../../Docs/Coverage/ledger-native-opentype.json) and [ledger-native-ibm-plex.json](../../Docs/Coverage/ledger-native-ibm-plex.json).

## Golden corpus

The ledgers record what is accepted. The golden corpus in [Docs/Coverage/golden](../../Docs/Coverage/golden) records what comes out: for every input a target accepts, a hash of its output. For MathML this is the markup and stylesheet. For a native backend it is the drawing of the display list (glyphs, rules, paths and metrics, rounded to 1/1000 point, without internal identities). It is the regression oracle of [ADR 0001](../../Docs/ADR-0001-ONE-GRAMMAR.md): internal routes and grammar versions may be merged or removed as long as the golden corpus does not change.

`golden.py` checks each target after its ledger. It fails when an input is newly accepted, no longer accepted, or renders differently, and lists those inputs. `--update` rewrites the golden files together with the ledgers. When a check fails, the new file is also printed in gzip and base64 between markers, so that a native run in CI can be recorded.

## Running

```bash
bash Tools/Coverage/run.sh
```

This builds `CoverageProbe` in release mode, renders the corpus (about two minutes on four cores) and compares the result with the ledger. It fails when anything covered in the ledger is no longer covered. It also fails when something new is covered, so that a change that adds coverage records it:

```bash
bash Tools/Coverage/run.sh --update
```

CI runs the check on Linux for every pull request and every commit to `main`.

### Native (macOS)

```bash
python3 Tools/Coverage/native.py
```

This builds `NativeCoverageProbe` in release mode and renders the corpus as PDF with all three backends. It runs the corpus in shards. If a shard crashes or hangs, it runs again one input at a time; the input that brings the renderer down is reported and counted as missing. Then each backend is checked against its ledger and golden file, with the same rules as above. `--update` rewrites them. A target without a ledger prints the ledger it would write, so that a first run in CI can be committed. CI runs the native check on macOS for every pull request and commit to `main` that touches the native renderer, the corpus or the native ledgers (`Scripts/CI/changed-areas.py`).

## Regenerating the corpus

When the census, the hand probes, the fixtures, KaTeX's tests, the chemical formulas or the probe rules change, regenerate the corpus and `rejected.jsonl`. This needs node and PyYAML, and uses the pinned KaTeX distribution in `ThirdParty/KaTeX-0.19.1/Distribution/katex.js` and the mhchem extension in `Source/contrib/mhchem`:

```bash
python3 Tools/Coverage/build_corpus.py
```

It fails if a hand probe is rejected by KaTeX, or if a surface has no accepted probe. Run `run.sh --update` afterwards and commit both files.

## Typst export

```bash
bash Tools/Coverage/typst.sh [--update]
```

This builds `TypstCoverageProbe`, exports the corpus through `TypstEngine`, downloads the pinned Typst CLI (`TYPST` names another binary of the same version) and runs `typst.py`: every accepted input must have an output, no output may contain `#` outside the exporter's templates, and every output must compile without errors or warnings with only Typst's embedded fonts. The ledger `Docs/Coverage/ledger-typst.json` counts exact, approximate and rejected inputs per surface, documentation example and fixture; `golden.py --target typst` compares the hash of every output. `--update` rewrites both. See [ADR 0002](../../Docs/ADR-0002-TYPST-OUTPUT.md).
