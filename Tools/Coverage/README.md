# KaTeX coverage

This directory measures how much of KaTeX 0.19.1 the public `latest` profile covers, and keeps CI from losing coverage. The plan to full coverage is in [Docs/COVERAGE-PLAN.md](../../Docs/COVERAGE-PLAN.md).

## What is measured

The corpus, `corpus.jsonl`, holds every input that KaTeX 0.19.1 accepts, from three sources:

- **Surfaces:** one or more probes for each of the 2,934 command surfaces in the [census](Census/README.md). The census lists 2,949 surfaces; the 14 render settings and `\]` are excluded (see `hand_probes.json`). Probes are generated from each surface's argument shape. A generated probe counts only if it contains the surface's spelling as a token. Surfaces that no generated probe can isolate have hand-written probes in `hand_probes.json`.
- **Documentation examples:** every code example in KaTeX's documentation, 1,245 accepted.
- **Fixtures:** the 217 distinct inputs of the fixture catalogue in `Sources/SwiftMathFixtureKit`.

Each case keeps the modes (inline, display) in which KaTeX accepts it. A case is covered when the public `MathMLEngine` renders it in at least one of those modes. The ledger, [Docs/Coverage/ledger.json](../../Docs/Coverage/ledger.json), records the status of every surface, example and fixture.

This measures source acceptance and MathML export. It does not compare the output with KaTeX, and it does not measure the native renderer.

## Running

```bash
bash Tools/Coverage/run.sh
```

This builds `CoverageProbe` in release mode, renders the corpus (about two minutes on four cores) and compares the result with the ledger. It fails when anything covered in the ledger is no longer covered. It also fails when something new is covered, so that a change that adds coverage records it:

```bash
bash Tools/Coverage/run.sh --update
```

CI runs the check on every push.

## Regenerating the corpus

When the census, the hand probes, the fixtures or the probe rules change, regenerate the corpus. This needs node, and uses the pinned KaTeX distribution in `ThirdParty/KaTeX-0.19.1/Distribution/katex.js`:

```bash
python3 Tools/Coverage/build_corpus.py
```

It fails if a hand probe is rejected by KaTeX, or if a surface has no accepted probe. Run `run.sh --update` afterwards and commit both files.
