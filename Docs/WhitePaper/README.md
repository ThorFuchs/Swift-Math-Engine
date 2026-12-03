# Architecture white paper

**Working draft 0.1 — 29 November 2026.** Not a frozen specification or release certificate.

- [Architecture.md](Architecture.md) — authoritative editorial source with eight GitHub-renderable Mermaid diagrams.
- [Architecture.pdf](Architecture.pdf) — compiled A4 reading edition with vector figures, reference links and page numbers.
- [build-pdf.mjs](build-pdf.mjs) — deterministic, dependency-free renderer for this paper.

## Build

From the repository root, with Node.js 22 or later:

```sh
node Docs/WhitePaper/build-pdf.mjs
git diff --exit-code -- Docs/WhitePaper/Architecture.pdf
```

The second command checks that regenerating the tracked edition leaves its bytes unchanged. The renderer is intentionally scoped to this paper's Markdown and figure layouts, not a general Markdown engine. When adding or reorganizing a figure, update and review the layout configuration. No engine, SwiftPM, CI, or runtime dependency is introduced.

## Editorial and publication contract

The accepted [SM00 architecture record](../SM00/ARCHITECTURE.md) and [decision record](../SM00/DECISIONS.md) remain authoritative. The package snapshot used in this edition is commit `63d72d270358534c6af69150c4f600c5670172d6`. The upstream KaTeX source reference is pinned to v0.19.1, commit `8000fbd4e29cca2c0cb1e88b745af3ed2f436b66`.

Before final publication:

- Reconcile every architectural claim and diagram with the frozen decisions and exact admitted manifest.
- Replace provisional API examples and migration status with qualified public interfaces and dated evidence.
- Rebuild from the final Markdown revision, validate PDF bytes, render and visually inspect every page, and check links and notices.
- Review attribution, redistribution and public-facing terminology; approve release separately.

This is a documentation-only working draft. It changes no production code or qualification gates.