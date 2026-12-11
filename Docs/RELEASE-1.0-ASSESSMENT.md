# Release 1.0 assessment (2026-12-09)

Baseline: `main` at `2af331d`, with module names as they were then. This assessment covers the code, the manifest, the tests, CI, documentation and the downstream fit with SwiftUI-MD. It ends with a proposed path to 1.0 and the decisions the owner needs to make.

## Summary

The engine itself is in good shape. The pipeline from TeX through notation to MathML, layout, Quartz and SwiftUI is implemented and heavily tested. Every migration milestone has a qualification record. What stands between the code and a 1.0 release is mostly packaging:

- the declared platforms
- the dependency policy
- a stable public API
- a normal CI gate
- user documentation

Commitment to semantic versioning makes the API question the hardest. Today about 2,850 public declarations would be frozen, many of them named after internal milestones.

## What is solid

- **Architecture.** Compilation, notation, font data, layout and presentation are cleanly separated, as in `Docs/SM00/ARCHITECTURE.md`. Portable targets have no Apple framework imports. SHA-256 goes through one adapter, `SwiftMathDigest`, which uses CryptoKit on Apple platforms and swift-crypto on Linux.
- **Safety.** There are no `fatalError` calls. Library code has only one `try!`, two `as!` and one `preconditionFailure`. Inputs are bounded by budgets and checked readers.
- **Tests.** About 35,000 lines of tests in 19 targets. They mix XCTest and Swift Testing, with no network access.
- **Supply chain.** Every GitHub Action is pinned by SHA and the Linux container by digest. The only external package is Apple's swift-crypto.
- **Platform reality.** The sources use no Apple API newer than macOS 14 / iOS 17 (`ContentUnavailableView`), plus `Mutex` (macOS 15) in tests only. The macOS 27.0 floor was a qualification choice, not a technical need. `Docs/PLATFORMS.md` has the details.

## Findings

Priorities: **P0** blocks 1.0. **P1** should be in 1.0. **P2** can follow.

### P0: blocks 1.0

1. **Platform floors** (fixed in this change, but not yet proven at runtime).
   - The manifest declared `.macOS("27.0")` only, so any macOS 15 / iOS 18 client failed resolution. SwiftUI-MD hit this: its `Adapters/SwiftUIMDMath` had to raise itself to macOS 27, and KaTeX cannot be retired.
   - The manifest now declares `[.macOS(.v15), .iOS(.v18)]`, and Linux is unchanged.
   - The new CI workflow proves that a macOS 15 / iOS 18 client compiles the whole product graph, including an iOS Simulator build.
   - Still open: running the tests on macOS 15 and on an iOS 18 simulator runtime.
2. **No CI gate** (fixed in this change). The 22 workflows each ran only on one milestone branch or by hand, so pushes and pull requests to `main` were not checked. `.github/workflows/ci.yml` now runs on every push and on pull requests to `main`.
3. **Tests cannot run from a clean checkout without setup.** Many tests need the original fixtures restored first (`Scripts/SM02.2/restore.py`), plus links and environment variables. Run bare, `swift test` fails, for example with "Original fixtures must be restored before execution" and a missing `Evidence/Archive/INDEX.json`.
   - `Scripts/CI/test.sh` now does that setup the same way the SM02.4.3 qualification does.
   - Longer term, the restore should be part of the test targets themselves, or the affected tests should move to a qualification package.
4. **Exact dependency pin.** `swift-crypto` is required as `exact: "5.2.0"`.
   - In a library, an exact pin conflicts with any other package in the client's graph that needs a different swift-crypto version. Vapor, swift-certificates and many other server packages depend on it.
   - SwiftPM resolves swift-crypto on Apple platforms too, even though it is only linked on Linux.
   - Recommendation: `from: "5.2.0"`, with the exact version kept in the committed `Package.resolved` for this repository's own qualification.
5. **Product and module names differ.**
   - Products are aliases. `SwiftMathNative` is the module `RhoeMathHeadless`, `SwiftMathTeX` is `RhoeMathTeX`, and `SwiftMathQuartz` is `RhoeMathQuartz`.
   - SwiftUI-MD's first NR07C RED did not compile because it imported `SwiftMathNative`.
   - There are 15 products on Linux and 22 on macOS, several of them duplicates.
   - 1.0 needs one naming scheme in which the product name equals the module name.
6. **The public API is not curated for semantic versioning.**
   - About 2,850 public declarations. 255 public types are in `RhoeMathModel` alone.
   - Test and qualification infrastructure ships as public products: `RhoeMathFixtureKit` (340 public declarations) and `SwiftMathBootstrap`. `RhoeMathContractFixtures` also holds public test types such as `PinnedEvidenceStore`, although it is not a product.
   - About 80 public names carry milestone tags, for example `W23ReferenceContext`, `OpenTypeW26AccentContract`, `loadE25CurrentNative` and `CoreTarget.presentationW23`.
   - Versioned profiles are public, non-frozen enums. `LayoutProfile` has 77 cases, including `…SharedV1`–`V15`. `HeadlessInput` has 23 cases and `MacroSelection` 22.
   - Adding `V16` breaks every client that switches over these enums. There is no "default" or "latest" profile, and the defaults that exist disagree:
     - `HeadlessRequest` defaults to the oldest route, `.math`.
     - `TeXCompiler()` uses `firstSlice`.
     - `export` defaults to `.candidate2025`.
7. **No simple entry point.**
   - The only one-call path is `HeadlessEngine().render(_:)`, and it is native-only.
   - On Linux, TeX → MathML takes about six steps through registry, source, request and outcome types.
   - The `RhoeMath.MathEngine` "facade" is an injection shell with no defaults.
   - No SwiftUI view accepts a TeX string.
8. **Notices.**
   - There is no root `NOTICE` file collecting the third-party attributions: KaTeX and STIX fonts under the OFL, and swift-crypto/BoringSSL on Linux. For Apache-2.0 projects a single `NOTICE` is the conventional place for them.
   - Font licences ship inside the resource bundles. The swift-crypto notices live only in `Docs/SM01/Notices/`.
   - `Docs/SM02.4.3/RightsAndNotices.md` still says that "broader public distribution remains a separate decision", but the repository is public.

### P1: should be in 1.0

1. **Resource weight.**
   - A TeX → MathML client pulls in about 24 MB of resources. `RhoeMathCatalog` alone is 20 MB, including 19 near-duplicate registry snapshots of about 0.9 MB each, one per milestone. `RhoeMathModel` adds 4 MB.
   - This matters for iOS app size.
   - Keep only the snapshots the supported profiles need, or move the historical ones into the test or qualification targets.
2. **User documentation.**
   - There is no DocC catalogue and no usage example.
   - There is no list of supported TeX commands, and no CHANGELOG, CONTRIBUTING or SECURITY file.
   - Doc comments on the entry points describe admission history rather than usage.
3. **Code health.**
   - 112 source lines are over 400 characters, and 37 are over 1,000.
   - Revision strings are chosen by long nested ternaries, for example `Notation.swift:349`, `CoreExporter.swift:261/329`, `KaTeXLayout.swift:559`, `OpenTypeLayout.swift:399` and `TextCompilation.swift:98`.
   - Some branches are redundant, such as `(V14 || V15)` after `V15` was already handled.
   - These should become table-driven before more versions are added.
4. **Crash sites in library code.**
   - About 40 force unwraps, for example `TeXCompiler.swift:124,153-155` and `OpenTypeGSUBAccentInventory.swift`.
   - Also `try!` in `FontStyles.swift:102`, `as!` in `OpenTypeStyledTextShaper.swift:109,115` and `preconditionFailure` in `KaTeX0191Dots.swift:33`.
   - Each needs either a proof comment or a typed error.
5. **Missing generator.** `Sources/SwiftMathTeX/KaTeX0191BuiltinMacros.swift` says it was generated by `Tools/RC1/s2_builtin_macros.cjs`, but that file is not in the repository.
6. **Linux coverage.** 49 layout test files are excluded on Linux because they use the native font provider. Portable layout is therefore tested on Linux only through the shared and OpenType tests.
7. **Personal data in committed evidence.** `/Users/thorfuchs/...` appears 26 times, in `Docs/SM01/Evidence`, `Docs/SM02.1` and `ThirdParty/KaTeX-0.19.1/source-resource-manifest.json`. Machine identifiers appear too. Remove or neutralise them going forward. Rewriting history is not proposed.

### P2: can follow 1.0

- **Repository weight for SwiftPM clients.** Every client clones the whole repository. That includes `Docs` (9.6 MB), `Specs` (5.8 MB), `Coordination` (5.4 MB) and two tarballs in `Docs/SM02.2`. Tests read some of these at runtime, so moving them means moving tests too. A separate qualification repository is the clean end state.
- **Stale process material.** 22 milestone workflows tied to merged branches, about 20 stale remote branches, and `Scripts/SM01/hosted-linux.sh`, which nothing references. Archive these rather than delete them. `test_manifests.py` checks the SM02.4.3 client templates byte for byte.
- **Other Apple platforms.** tvOS, visionOS and Mac Catalyst are not declared. The portable products would probably work there, but nothing checks it.
- **Manifest-conditional products.** Native products exist only when SwiftPM runs on a macOS host. A cross-platform client must reference them inside its own `#if os(macOS)` block, which is the pattern SwiftUI-MD already uses. The alternative is to declare every product everywhere and guard the sources with `#if canImport(CoreText)`. That is a larger change, and the milestone scripts check Linux absence, so it is only worth doing if a client actually needs it.

## Downstream fit: SwiftUI-MD

- SwiftUI-MD declares macOS 15 / iOS 18.
- Its optional `Adapters/SwiftUIMDMath` pins this repository at exact revision `2af331d` and had to raise its own floor to macOS 27.
- KaTeX retirement (NR10 wave 7) waits on "a compatible engine release" that supports macOS 15 / iOS 18.

With this change:

1. After the CI workflow is green, the adapter can move its pin to the new revision and lower its floors to macOS 15 / iOS 18.
2. Its iOS Simulator floor check can then include the adapter.
3. A tagged pre-release would let it replace the exact revision with a version range, which its own release rule (NR01) requires.

## Proposed path to 1.0

| Wave | Content | Gate |
| --- | --- | --- |
| 0 | Platform floors macOS 15 / iOS 18, CI gate, restore-aware test script, platform statement, this assessment | `CI` green on Linux and macOS, including the iOS Simulator floor build |
| 1 | `swift-crypto` → `from: "5.2.0"`. One product naming scheme where product = module. SwiftUI-MD adapter moves to the new revision at macOS 15 / iOS 18. Tag **0.1.0** so downstream can depend on a range. | CI green. SwiftUI-MD NR07C green at the lowered floors. |
| 2 | Runtime qualification: portable and native tests on an iOS 18 simulator runtime, and on macOS 15 where a runner is available | Recorded test runs on the floor operating systems |
| 3 | API curation. Products reduced to the 1.0 set. Fixture and contract types become `package` or test-only. Versioned profiles go behind a stable `latest`/default selection. A one-call facade (TeX → MathML / layout / PDF / SwiftUI view). Public API baseline check in CI. | API review, then a symbol-graph baseline committed |
| 4 | Documentation and legal: DocC with usage articles, supported-commands list, `NOTICE`, `CHANGELOG`, `SECURITY`. Personal paths removed from tracked files. | Docs build in CI. Notices reviewed. |
| 5 | Resource diet: catalog snapshots trimmed to the supported profiles. | Size budget per product recorded |
| 6 | **1.0.0-rc.1** → SwiftUI-MD adopts `from: "1.0.0-rc.1"` → **1.0.0** | Owner release approval |

## Decisions taken (2026-12-09)

1. **Naming:** `SwiftMath*` everywhere, and product = module. Every `RhoeMath*` target, module and product was renamed. Persisted wire identities, such as `RC1.S2.RhoeTeX…` revision strings, keep their recorded values, because fixtures and receipts depend on them. The MathML output carries no Rhoe name: its target URN, attributes and classes are `swiftmath`.
2. **Dependency policy:** `swift-crypto` is required `from: "5.2.0"`. The committed `Package.resolved` keeps the exact version this repository qualifies with.
3. **Early tag:** `0.1.0` unblocks SwiftUI-MD without freezing the API. `0.x` minor releases may change the API.
4. **One public source profile.** It is the union of the two grammars that exist today: the standard math route runs first, and a source it rejects runs on the shared macro and text route (`sharedV15`). A source both reject fails with the diagnostics of both. Every versioned profile and route is package-internal. Merging the two grammars into one is later engine work. On the 235 KaTeX fixtures it was measured against, the union accepts 200: 127 on both routes, 61 only on the standard route and 12 only on the macro route.
5. **Product set:** three products.
   - `SwiftMathStructural` (all platforms): `MathMLEngine`, TeX to Presentation MathML.
   - `SwiftMathNative` (macOS, iOS): `HeadlessEngine`, TeX to PDF, PNG or MathML.
   - `SwiftMathSwiftUI` (macOS, iOS): `MathDisplayListView`. It re-exports `SwiftMathNative`.

   Every other target, including the fixture kit, bootstrap and contract targets, is internal. All former `public` declarations became `package`, and only the surface the three entry points need is `public`. Tests keep using the internal routes, because `package` access spans the whole package.

This settles P0 findings 4, 5 and 6 and most of 7. A layout-only entry point and a TeX-string SwiftUI view are not public yet. The public API baseline check (wave 3) is still to do.
