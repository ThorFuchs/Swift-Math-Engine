# Swift Math Engine
## From KaTeX to a native mathematical publishing architecture

**Architecture white paper · Working draft 0.1 · 29 November 2026**

**Status:** Design narrative, not a frozen specification, release announcement, or compatibility certificate. The engine is under controlled migration from RhoeMath. This paper describes the intended architecture and distinguishes accepted design boundaries, existing package structure, and future work. The [SM00 architecture record](../SM00/ARCHITECTURE.md) and [accepted conditions](../SM00/DECISIONS.md) take precedence.

## Abstract

Mathematical typesetting is both a language-processing and a typography problem. KaTeX provides an exceptionally useful reference: a TeX-compatible frontend, a typed parse tree, mathematical spacing and font metrics, and independent HTML and MathML builders. Swift Math Engine builds on that foundation while making notation, resource policy, geometric layout and output media independent concerns.

The target is a native Swift engine that compiles selected mathematical source to validated presentation notation, preserves source provenance, projects that notation into structural formats, and supports independent KaTeX-compatible and OpenType MATH layout routes. Each geometric route produces a portable display list with explicitly identified resources. Native drawing adapters can reuse resolved layout without reinterpreting TeX. Structural clients need neither physical fonts nor a native drawing stack.

This design aims to support document readers, native editors, static-site publishing, accessible mathematical markup and server-side structural processing. It is not a computer algebra system, a complete TeX distribution, or a claim of universal compatibility.

**The central principle: compile once, lay out once per resolved profile, export many.**

## 1. Design motivation and scope

The project began with a native implementation inspired by KaTeX. RhoeMath added increasingly explicit mathematical contracts, source fidelity, font and resource policies, native geometry, and an evidence-oriented qualification environment. Swift Math Engine consolidates these capabilities into a maintainable package architecture rather than replacing them through a clean-room rewrite.

Three goals drive the design:

- Preserve the observable behavior of the admitted donor and use a precisely pinned KaTeX reference for supported TeX behavior.
- Separate notation, structural export, layout and drawing so that consumers can depend on only the capabilities they need.
- Make compatibility, resource identity, error behavior and execution safety explicit, independently verifiable contracts.

Non-goals are equally important. The engine does not evaluate expressions, infer mathematical equivalence, provide arbitrary LaTeX document processing, or guarantee that different fonts produce identical geometry. Browser rendering, physical rendering, semantic accessibility and source fidelity have different acceptance criteria. No unsupported route may be silently replaced by a different backend.

The document uses *inherited* for a principle found in KaTeX, *re-engineered* for a substantially different boundary or implementation, and *extended* for additional capability. These are architectural categories, not claims of source-code ownership or percentage of reused code.

## 2. KaTeX: the reference architecture

KaTeX v0.19.1 is the pinned language reference; the project records upstream commit 8000fbd4e29cca2c0cb1e88b745af3ed2f436b66. Its actual frontend is not a simple sequence of independent batch stages. The parser requests expanded tokens from the macro expander, which in turn consumes tokens from the lexer. Math/text modes, grouping, namespace state, symbols, environments and command handlers participate in parsing.

~~~mermaid
flowchart TB
  A["TeX source / settings"] --> B["Parser + macro expander + lexer"]
  B --> C["Internal ParseNode tree"]
  C --> D["buildHTML: geometry and DOM"]
  C --> E["buildMathML: presentation tree"]
  D --> F["HTML / CSS / SVG fragments"]
  E --> G["MathML"]
  F --> H["Web delivery"]
  G --> H
  classDef inherited fill:#eef2f6,stroke:#64748b,color:#172b42;
  class A,B,C,D,E,F,G,H inherited;
~~~

*Figure 1. KaTeX's shared parse tree and independent output builders. The frontend box denotes cooperating components, not three isolated batch passes.*

KaTeX's function registration combines parser-facing command properties and a handler with optional HTML and MathML builders. The builders are stored separately and are not used by the parser. This arrangement supports coherent command implementations while allowing both output paths to consume the same parse-node structures. The HTML builder performs significant mathematical geometry itself, including dimensions, spacing, delimiter construction and style changes; the browser supplies the final DOM/CSS rendering. It would therefore be inaccurate to describe KaTeX as merely passing raw math to a browser.

The MathML builder already demonstrates the value of a separate structural representation. Swift Math Engine generalizes that split: mathematical notation becomes a first-class interchange and validation boundary, while native drawing is derived from a separately identified geometric representation.

Sources: upstream [Parser.ts](https://github.com/KaTeX/KaTeX/blob/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66/src/Parser.ts), [parseTree.ts](https://github.com/KaTeX/KaTeX/blob/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66/src/parseTree.ts), [defineFunction.ts](https://github.com/KaTeX/KaTeX/blob/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66/src/defineFunction.ts), and [buildTree.ts](https://github.com/KaTeX/KaTeX/blob/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66/src/buildTree.ts).

## 3. The Swift Math Engine target

The architecture has three reusable capabilities: compilation, layout and rendering. A structural export branches directly from authorized notation; it need not request native layout. A physical output branches through a selected typography and layout route. New source languages and additional adapters are deliberately sequenced after compatibility and equivalence work.

~~~mermaid
flowchart TB
  T["KaTeX-compatible TeX"] --> F["Frontend and explicit registry"]
  N["Future notation frontend"] -.-> I["Validated notation + provenance"]
  F --> I
  I --> M["MathML: explicit policy"]
  I -.-> X["Future XML / Typst"]
  I --> K["KaTeX compatibility layout"]
  I --> O["OpenType MATH layout"]
  KF["Pinned KaTeX resources"] --> K
  OF["Pinned STIX resources"] --> O
  K --> L["Portable display list"]
  O --> L
  L --> Q["Quartz / PDF / PNG"]
  L --> U["Optional SwiftUI presentation"]
  L -.-> S["Future SVG adapter"]
  classDef inherited fill:#eef2f6,stroke:#64748b,color:#172b42;
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class T,KF inherited;
  class F,M,K changed;
  class N,I,X,O,OF,L,Q,U,S extended;
~~~

*Figure 2. Target logical data flow. Gray: inherited principles; blue: re-engineered boundaries; teal: extended capabilities. Dashed paths identify later additions, not available products. Solid paths describe the accepted architecture, not necessarily a qualified destination implementation.*

The diagram separates logical flow from SwiftPM dependencies. A logical box can initially live within an existing donor module. In particular, the canonical model and shared layout module remain intact during migration and equivalence; splitting them prematurely would make behavioral conservation harder to demonstrate.

An application can compile notation once and independently attempt multiple structural projections. It can then open a layout session for each required profile, reuse that session for supported physical formats and raster densities, or retain an immutable display-list snapshot. Reusing geometry across arbitrary fonts or layout sizes is not supported by this principle: changing the physical profile requires a new layout.

## 4. Language and notation: source is not geometry

A TeX parser is responsible for syntax and expansion, not for choosing a final drawing technology. The project retains explicit source-profile and registry selections. Source identity, revision, exact UTF-8, spans, expansion sites and contributors remain meaningful even when different source fragments lower into the same notation structure.

~~~mermaid
flowchart LR
  A["Exact source and policy"] --> B["Frontend / validation"]
  B --> C["Live authorized compilation"]
  C --> D["Canonical presentation notation"]
  C --> E["Decodable inspection"]
  E -.-> F["Recompile or validate"]
  F --> B
  D --> G["Structural projection"]
  D --> H["Layout"]
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class A,B changed;
  class C,D,E,F,G,H extended;
~~~

*Figure 3. Authority and provenance. The inspection path is intentionally not a way to manufacture live compiler authority.*

An ordinary validated document and live authenticated results for selected text or macro routes are distinct kinds of authority. An opaque compilation is the proposed shared facade abstraction over those results. A decoded inspection is useful for exchange, debugging and analysis; it cannot simply assert that it was produced by the live compiler. A new compilation or separately reviewed interchange validation is required.

Consider the TeX input `\\frac{a}{b}`. The presentation notation describes a fraction, its numerator and denominator, and the relevant style and provenance. The glyph chosen for a, the width of the rule, the numerator's baseline and its final pixel density do not belong in that language-independent structure.

A future native notation grammar or programmatic construction API may express that fraction differently, while lowering to the same validated contract. That frontend is a future capability, not an implemented alternative language or a promise of a particular DSL syntax. The product name SwiftMathNative has a different meaning in the migration plan: it is the proposed alias for the donor's headless native rendering target.

The model represents mathematical presentation. For example, it can retain the structure of an integral without determining its value; its source fidelity is not a claim that algebraically equivalent expressions canonicalize to the same tree.

## 5. Typography and geometry: two explicit policies

KaTeX's mathematical spacing, styles, glyph metrics and construction algorithms are a valuable compatibility reference. Native mathematical publishing also needs a font-oriented layout path that can use OpenType MATH data. The project therefore retains two independently selected algorithms with a shared physical output contract.

~~~mermaid
flowchart TB
  I["Validated notation"] --> K["KaTeX layout policy"]
  I --> O["OpenType MATH policy"]
  R["KaTeX metric and font closure"] --> K
  S["STIX MATH and text font closure"] --> O
  K --> L["Display operations + resource IDs"]
  O --> L
  classDef inherited fill:#eef2f6,stroke:#64748b,color:#172b42;
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class R inherited;
  class K changed;
  class I,O,S,L extended;
~~~

*Figure 4. Independent layout algorithms converge on a shared physical contract. They do not fall back into one another.*

The KaTeX route uses a pinned metric and resource policy and is evaluated against the applicable reference geometry. The OpenType route uses a qualified font closure, with STIX as the reference family, and a separate policy for mathematical constants, variants, assemblies, italic corrections and kerns where supported. Matching the other route's pixels is not its purpose.

The two policies share concepts such as math styles, baseline alignment, advances, ink extents and rule placement. They do not necessarily share an implementation for each construction. The existing shared layout target is conserved through equivalence before any proposed separation into common geometry and separate backend targets.

OpenType MATH is a major architectural capability, not a frozen default for all requests. Selection of a new default, expanded font coverage, and additional glyph/layout cases require independent review. Unsupported cases and missing or incompatible resources must produce explicit outcomes; silent substitution would destroy the meaning of a compatibility receipt.

Reference: [OpenType MATH table specification](https://learn.microsoft.com/en-us/typography/opentype/spec/math), [STIX Fonts](https://github.com/stipub/stixfonts).

## 6. The portable display list and rendering boundary

A layout result describes physical operations: resolved positions and dimensions, drawing primitives, glyph/face identity, node ownership, resource references and producer policy. This representation isolates mathematical construction from the mechanism used to draw it.

~~~mermaid
flowchart TB
  A["Layout: boxes, baselines, glyphs"] --> B["Portable display list"]
  B --> C["Quartz drawing"]
  C --> D["PDF"]
  C --> E["PNG"]
  C --> F["SwiftUI presentation"]
  B -.-> G["SVG + verified outlines"]
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class A changed;
  class B,C,D,E,F,G extended;
~~~

*Figure 5. Drawing adapters consume already-resolved mathematical geometry. The SVG route remains planned.*

For a fraction, the layout policy has already chosen numerator and denominator positions, rule thickness, gaps and overall dimensions. The renderer draws those operations. It does not need to know how to parse a fraction or determine its math style. Conversely, the canonical notation does not embed a native font handle or graphics context.

Resource identity is not resource ownership. Physical handles stay inside the provider or renderer, and a portable snapshot does not by itself confer permission to draw with a live native resource. Any independently reauthenticated rendering from such a snapshot requires a reviewed contract.

The native PDF and PNG paths are initially Apple-platform capabilities. Their supported layout profiles, clipping, padding, scale, foreground/background and pixel budgets are request-policy concerns. Future SVG serialization needs an independently qualified outline provider and explicit viewBox, clipping and color behavior. No claim is made that PDF, raster, SVG and browser rendering must be byte-identical.

## 7. Structural publishing without a drawing stack

MathML is the immediate structural route. Its Core and broader Presentation targets have distinct policies, capability gaps and producer identities. The structural facade must retain those distinctions, including bounded unsupported outcomes. An unsupported export should not destroy the authorized compilation for another target.

| Output family | Authoritative input | Layout needed? | Target status |
| --- | --- | --- | --- |
| MathML Core / Presentation | Validated notation | No | Migrated structural surface; qualification scoped by policy |
| Notation XML | Validated notation | No | Planned versioned interchange |
| Typst source | Validated notation | No | Planned subset translation |
| PDF / PNG | Display list and native session | Yes | Donor native route; destination migration and equivalence required |
| SwiftUI | Native display-list drawing | Yes | Opt-in native consumer |
| SVG | Display list and outline provider | Yes | Planned adapter |

XML needs a versioned interchange contract with node identity, scopes and provenance references; decoding must not fabricate authenticated compiler results. Typst translation needs target-specific escaping, supported-subset definitions and explicit loss or refusal. A Typst or MathML host can perform its own layout, so structural fidelity and native visual fidelity are different claims.

A document reader could use MathML for browser presentation, native PDF or SwiftUI for a geometric path, and eventually Typst for host-controlled pagination. A static-site system could emit structural MathML without a native drawing dependency. These are use cases for the intended architecture, not current integration announcements.

## 8. Execution, safety and the native session

Native execution introduces thread, lifetime and resource-ownership constraints. The accepted design uses a scoped synchronous layout session on its creating thread, with borrowing and nonescape restrictions where supported. Request-local macro, work and font state allow independent calls without accidental cross-request contamination.

~~~mermaid
flowchart TB
  A["Immutable resources and registry"] --> B["Request A: local state / budget"]
  A --> C["Request B: local state / budget"]
  B --> D["Scoped native session A"]
  C --> E["Scoped native session B"]
  D --> F["Immutable snapshots / bytes"]
  E --> G["Immutable snapshots / bytes"]
  D --> H["Invalidate and release"]
  E --> H
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class A,B,C changed;
  class D,E,F,G,H extended;
~~~

*Figure 6. Request isolation and scoped resource ownership. No live native handle escapes its valid session.*

The proposed consumer contract separates a structural engine that compiles and exports from a native engine that opens a layout session for an authorized compilation. The following is conceptual pseudocode, not a shipped API:

~~~swift
let compilation = try structural.compile(input)
let mathML = try structural.export(compilation, to: mathMLPolicy)
let artifacts = try native.withLayout(compilation, using: options) { session in
    let pdf = try session.render(pdfRequest)
    let png = try session.render(pngRequest)
    return (pdf, png)
}
~~~

The session is valid only within its scope and on its owning thread. It checks active leases and resource ownership, invalidates on every exit, and releases native resources after success, errors and cancellation. Only immutable snapshots or artifact bytes may escape. A different thread must acquire its own valid session rather than reusing the live handle.

Resource safety is broader than session ownership: parser recursion, macro expansion, traversal, allocation and pixel budgets must be bounded as defined by the admitted route. Recovery is a property to demonstrate, not assume. Negative-then-positive and cancellation-then-success sequences on the same engine, wrong-thread and expired-lease attempts, and compiler-enforced lifetime witnesses are essential acceptance controls. Process-isolated qualification witnesses remain distinct from guarantees of process isolation in production.

## 9. Package architecture and platform strategy

The package graph expresses the most important dependency rule: portable notation and structural products do not import the Apple-native rendering closure. The accepted design keeps the current donor module identities through migration, while later products and refactoring require review.

~~~mermaid
flowchart TB
  A["Structural consumer"] --> B["SwiftMathStructural"]
  B --> C["RhoeMathTeX / RhoeMathMathML"]
  C --> D["RhoeMathModel / Notation / Catalog"]
  E["Native consumer: target"] --> F["Headless / Quartz / Apple providers"]
  F --> G["RhoeMathLayout / FontData"]
  G --> D
  G --> H["Verified font resources"]
  D --> I["SwiftMathDigest: internal"]
  G --> I
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class A,B,C,D,I changed;
  class E,F,G,H extended;
~~~

*Figure 7. Simplified dependency direction (consumer to dependency), not an exact SwiftPM target graph. The native branch is the intended closure.*

The manifest inspected at baseline commit 63d72d270358534c6af69150c4f600c5670172d6 declares Swift tools 6.4, Swift language mode 6, macOS 27 and the pinned Swift Crypto 5.2.0 dependency. It already exposes the following building blocks:

| Domain | Declared targets or products at the baseline |
| --- | --- |
| Bootstrap / internal integrity | SwiftMathBootstrap, SwiftMathDigest |
| Foundation model and catalog | RhoeMathModel, RhoeMathNotation, RhoeMathCatalog, RhoeMath |
| TeX and MathML | RhoeMathTeX, RhoeMathMathML; SwiftMathTeX and SwiftMathMathML product aliases |
| Portable structural composition | SwiftMathStructural |
| Layout and resources | RhoeMathLayout, RhoeMathFontData, RhoeMathKaTeXResources, RhoeMathOpenTypeResources |
| Qualification | RhoeMathFixtureKit, RhoeMathContractFixtures, dedicated test targets |

The manifest is evidence of declared structure, not of complete behavior or platform availability. The proposed SwiftMathNative alias is not declared in this baseline manifest; preserving HeadlessEngine and admitting a future shared-compilation native facade are distinct work.

SwiftMathDigest is an internal SHA-256 boundary: native CryptoKit on Apple platforms and the pinned Apple Swift Crypto product on Linux. Dependency-specific values must not leak into public contracts. Logical JSON catalogs and physical font resources have separate closures. The structural product targets qualified Linux and macOS consumption; native drawing is initially macOS-specific. Portable geometry, other operating systems, iOS, and alternative resource or drawing providers need their own admission. Lab remains a qualification consumer, not an owner of engine semantics.

See the [platform matrix](../SM00/PLATFORMS.md), [product graph](../SM00/ProductGraph.json), and [baseline manifest](https://github.com/ThorFuchs/Swift-Math-Engine/blob/63d72d270358534c6af69150c4f600c5670172d6/Package.swift).

## 10. Comparison at a glance

| Concern | KaTeX | Swift Math Engine target | Evolution |
| --- | --- | --- | --- |
| Input | TeX-compatible source | Same reference; future independent notation frontend | Extended |
| Parsing | Lexer, expansion, parser, functions | Native Swift, explicit selected profiles and bounded state | Re-engineered |
| Model | Internal parse nodes | Validated presentation notation and authority boundaries | Re-engineered |
| Source fidelity | Source locations and source annotation | Identity, UTF-8 spans, expansion and contributors | Extended |
| Typography | TeX style and KaTeX metrics | Distinct compatibility and OpenType MATH policies | Extended |
| Layout | HTML-oriented geometry | Shared physical contract independent of final medium | Re-engineered |
| Structural export | Presentation MathML | Explicit MathML policies, future XML and Typst | Extended |
| Physical export | Web HTML/CSS/SVG fragments | Native PDF/PNG, optional SwiftUI, planned SVG | Extended |
| Dependencies | JS web/Node ecosystem | Native Swift; separate structural/native closures | Re-engineered |
| Safety | Expansion limits and settings | Explicit work budgets, request and resource lifetime contracts | Extended |
| Evidence | Upstream tests and reference behavior | Pinned upstream plus donor comparison and scoped qualification | Extended |

The comparison does not assert that KaTeX lacks abstraction, resource controls or tests. Its architecture is exceptionally appropriate for its own delivery model. Swift Math Engine broadens the set of independently usable capabilities and introduces contracts required by native execution and multi-format publishing.

## 11. Qualification and migration

Architecture must be supported by evidence. The project uses a sealed donor and controlled migration to avoid conflating new structure with demonstrated equivalence. Accepted SM00 conditions require exact resource, policy and producer identities, independent captures and narrow reviewed exceptions.

~~~mermaid
flowchart LR
  A["SM00: architecture review"] --> B["SM01: bootstrap"]
  B --> C["SM02: conserve donor"]
  C --> D["SM03: prove equivalence"]
  D --> E["SM04: authority transfer"]
  E -.-> F["RC1: separately qualified expansion"]
  classDef changed fill:#e7effb,stroke:#3866ab,color:#172b42;
  classDef extended fill:#e4f3ef,stroke:#177b70,color:#172b42;
  class A,B,C,D,E changed;
  class F extended;
~~~

*Figure 8. Accepted migration sequence. This is a gate dependency diagram, not a completion report.*

SM01 establishes package and digest integrity. SM02 imports the donor in reviewable increments, preserving identities, fixtures and defaults. SM03 compares independent donor and destination execution under matched, explicit policies. SM04 transfers development authority only after the required reviews. Compatibility coverage, visual comparisons, browser and GUI qualification, broader safety, OpenType default selection and new adapters remain separate release-candidate work. This draft does not assign new official sprint identifiers.

Equivalence requires more than a passing test count. The comparison contract binds exact case membership, source/build identities, resource pins and observation schemas. It rejects missing or duplicate cases, missing required observations, unexpected artifacts, stale receipts and overbroad aliases. Saved artifact bytes are checked against their manifests; representation-level comparisons use identified independent readers. Expected failures, reviewed gaps and deferred observations remain visible. A focused seam witness does not substitute for the complete gate.

Release claims should be scoped separately to frontend behavior, structural export policy, geometry and font profile, physical format, platform and execution mode. A result may be qualified for one route while another remains explicitly unsupported. The [migration plan](../SM00/MIGRATION.md) and [SM03 equivalence contract](../SM00/EQUIVALENCE.md) define the authoritative admission process.

## 12. Architectural decisions and freeze criteria

These summaries map to the accepted SM00 architecture decisions, rather than introducing a competing normative identifier series.

| Decision | Architectural consequence |
| --- | --- |
| AD-01: input and authority | Preserve selected source profiles, provenance and distinct validation/inspection authority. |
| AD-02: IR and display lists | Keep physical resource handles out of portable values; postpone splitting until equivalence. |
| AD-03: structural products | Structural compilation/export does not require fonts, layout or native drawing. |
| AD-04: backend policies | Independent KaTeX and OpenType routes; no silent cross-backend fallback. |
| AD-05: native and UI | Apple-specific native providers and opt-in SwiftUI remain separate from portable consumers. |
| AD-06: adapter admission | MathML policies remain distinct; XML, Typst and SVG receive individual contracts. |
| AD-07: defaults and versions | Preserve admitted defaults and identities; separately review changes. |

R1–R7 in the accepted conditions additionally govern digest integrity, dependency graph conservation, scoped native sessions, headless identity, execution hosts, redistribution and hardened comparison.

Before version 1.0 of this paper is frozen, the project should reconcile every figure with the final architecture decision record and exact manifest, replace migration-status statements with dated qualification references, publish the actual admitted API signatures and platform matrix, document intentionally unsupported features, verify license and attribution notices, and compile the final Markdown/PDF from the same revision. Any change to the architecture must first be reflected in the appropriate decision record, not silently introduced by the white paper.

## 13. Conclusion

Swift Math Engine preserves the mathematical typesetting heritage of KaTeX while making native compilation, validated notation, typography, geometry and publishing independent capabilities. RhoeMath provides the engineering heritage and the behavioral baseline; Swift Math Engine provides a controlled path to a clearer, more reusable package architecture.

The long-term value is not an ever-growing list of output formats. It is that every format, frontend and layout profile can be admitted against a specific contract without forcing unrelated consumers to inherit its dependencies or semantics. This allows mathematical fidelity, native execution safety, and portability to advance together.

## References and document history

- [Swift Math Engine: SM00 target architecture](../SM00/ARCHITECTURE.md), [accepted conditions](../SM00/DECISIONS.md), [platforms](../SM00/PLATFORMS.md), [migration](../SM00/MIGRATION.md), [equivalence](../SM00/EQUIVALENCE.md).
- [Source baseline](https://github.com/ThorFuchs/Swift-Math-Engine/tree/63d72d270358534c6af69150c4f600c5670172d6); [W23Contract: pinned upstream identity](https://github.com/ThorFuchs/Swift-Math-Engine/blob/63d72d270358534c6af69150c4f600c5670172d6/Sources/RhoeMathModel/W23Contract.swift).
- [KaTeX v0.19.1 source](https://github.com/KaTeX/KaTeX/tree/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66), [upstream license](https://github.com/KaTeX/KaTeX/blob/8000fbd4e29cca2c0cb1e88b745af3ed2f436b66/LICENSE). KaTeX and its contributors are credited for the original reference architecture; the diagrams in this paper are original explanatory illustrations, not upstream figures.
- [OpenType MATH specification](https://learn.microsoft.com/en-us/typography/opentype/spec/math), [MathML Core](https://www.w3.org/TR/mathml-core/), [STIX Fonts](https://github.com/stipub/stixfonts).

**Redistribution note:** This paper makes no new license grant for migrated code, fonts, or qualification assets. The project redistribution review and applicable upstream notices govern those materials.

| Version | Date | Scope |
| --- | --- | --- |
| 0.1 | 2026-11-29 | First public-facing working draft aligned to SM00; architecture not frozen. |
| 1.0 | Pending | Final architecture and qualification review; publication approval. |

The Markdown source is authoritative for this draft. The PDF is a reading edition generated from it; diagrams are schematic rather than conformance evidence.
