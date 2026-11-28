# Swift Math Engine architecture proposal

Swift Math Engine compiles selected mathematical input into validated presentation notation. It can serialize that notation or derive a physical layout and render it. It does not evaluate equations or promise symbolic simplification. The sealed donor remains the execution authority until SM03 accepts the migrated baseline and SM04 approves cutover.

The source is private `ThorFuchs/RhoeMath`, sealed commit `591a1745c4243d28b460c33d2fa47d94f05fbd51`, qualified implementation `aefc4ebb9d46713f33ffaaf2f7fdd781d0c379c7`, tree `b3dfe605a0668d522fbda513040958b39028c9ce`. The admission receipt SHA-256 is `901c396037f041a2bfe8ae5118459a85bcb644e73c176da8665bb9565ed30116`. The private destination `ThorFuchs/Swift-Math-Engine` starts at `58d98f4d38041ea29d84839062d95548e4882268` (tree `327d7d9fb8f1536a5f1cb1d5bb9b2a770e596d93`), with README, gitignore and Apache 2.0 license.

```mermaid
flowchart LR
  TS[KaTeX-compatible TeX] --> FE[TeX frontend and registry]
  FE --> IR[Validated notation and provenance]
  FUT[Future notation lowering] -. after compatibility .-> IR
  IR --> ML[MathML Core or Presentation by explicit policy]
  IR -. later .-> XT[Interchange XML and Typst source adapters]
  IR --> K[KaTeX compatibility layout]
  IR --> O[OpenType MATH layout]
  KF[Pinned KaTeX metrics and font closure] --> K
  OF[OpenType MATH data and pinned STIX closure] --> O
  K --> DL[Portable display list and font identities]
  O --> DL
  DL --> Q[Quartz PDF and PNG]
  DL -. later .-> SVG[SVG adapter]
  Q --> UI[Independent SwiftUI presentation]
```

The diagram shows data flow. See the [platform and tooling matrix](PLATFORMS.md) for consumer closures and execution requirements. [ProductGraph.json](ProductGraph.json) records SwiftPM dependency direction and each product's transitive closure. [Package.proposed.swift.txt](Package.proposed.swift.txt) is the inactive SM02 product manifest sketch. Import modules keep their donor names for the equivalence baseline. Product aliases do not change Swift import names. Host-specific products are declared only on macOS until a supported destination host is qualified. Development targets and standalone Lab entry points are recorded separately in [DonorTargets.json](DonorTargets.json).

| Decision | Proposed boundary |
|---|---|
| AD-01 Input and authority | KaTeX 0.19.1 source and registry policies are explicit. Carry exact UTF-8, source keys/revisions, spans, expansion sites and contributors into immutable notation. Plain validated input, live compiled authority and decodable inspection are distinct. Inspection can be recompiled or separately validated for interchange and cannot issue live compiler authority. Keep ARCH-03 sequencing for another notation frontend. |
| AD-02 IR and display lists | Keep value types and validation in the Foundation-only donor model initially. Expose notation and display-list products that share it. Display outputs record operations, node ownership, coordinates, resources and producer policy. Resource identities are values. Physical handles live with the renderer or provider. IR splitting and wire schema changes require a later review. |
| AD-03 Structural products | Compose TeX and MathML in `SwiftMathStructural`. It imports neither the layout nor Apple/native resource graph. The catalog bundles logical JSON and historical card metadata, not physical fonts. CryptoKit in the catalog is the concrete Linux portability seam. Introduce one reviewed SHA-256 byte-compatible module boundary at SM01/SM02, with exact digest and serialization controls and an approved Linux implementation. Apple Foundation is not required on Linux. Swift's Foundation implementation and bundle resolution must be proven by an external consumer. |
| AD-04 Two backend policies | The donor's KaTeX and OpenType algorithms are distinct but share a physical contract and a module. Preserve that module in SM02. Supply independent backend entry points and explicit provider/closure selection, with no fallback from either route into the other. Post-equivalence target split requires moving shared geometry and errors such as Ink and Unsupported into a common layout target. The eventual dependency edges are in ProductGraph.json. |
| AD-05 Native and UI | Keep Apple font preparation, Quartz and ImageIO in macOS products. The CoreText-bearing native contracts stay outside structural consumers. SwiftUI depends on display-list drawing and remains opt-in. Lab is an internal macOS consumer and reference browser, with no ownership of compiler or renderer semantics. |
| AD-06 Adapter admission | Existing MathML target IDs and distinctions between Core and broader Presentation stay explicit. Plan XML as a separately versioned notation interchange using IDs, scopes and provenance references. Plan Typst as a supported-subset source translation with escaping and explicit loss/refusal. Plan SVG as display-list serialization using verified glyph outlines and explicit viewbox/clip/color policies. Each gets its own product only when implemented and qualified. |
| AD-07 Versioning and defaults | Keep ordinary input, inline, established OpenType profile when selected, and the donor's required explicit output. Treat historical profiles, caps, source/resource pins, diagnostics and serialized producer IDs as data to conserve. A package/module rename alone gives no authority to rewrite them. OpenType as a new default is a separate decision after equivalence. |

## Sealed public entry points

| Existing surface | SM02 conservation and proposed consumer route |
|---|---|
| MathEngine in RhoeMath | Retain its injected compiler, preparation, layout and exporter protocols and explicit unavailability outcomes for missing providers. Preserve synchronization assumptions. Build the structural facade using the existing compiler and exporter while retaining the injected engine's default construction. |
| TeX compiler, validated notation and authenticated macro/text results | Conserve ordinary and selected entry points, inspection/recompile boundaries and exact profile identities. The facade returns the appropriate validated or authenticated authority. |
| CoreExporter | Preserve export, exportText and exportMacro with CoreTarget policy and producer revision. Expose the same outcomes from the portable structural composition, including bounded Presentation behavior and Core gaps. |
| HeadlessEngine and HeadlessRequest | Keep render, executeShared and exportSharedPresentation. Preserve request validation, cancellation, shared execution and error mapping. The existing request defaults remain ordinary math, inline, 20-point content, 2-point padding, black foreground, clear background, 16,777,216 maximum pixels, existing EngineBudgets and established OpenType selection if requested. Output remains explicit. |
| QuartzRenderer, QuartzPDF and SwiftUI views | Preserve the drawing and viewport contracts, PDF and PNG bytes, and opt-in view behavior. Physical render requests can share one layout session and select a raster density or format within supported policies. |

## Proposed consumer surface

These signatures describe capability and ownership. SM02 first carries the existing APIs and test entry points through unchanged. It adds a composition entry point only through the existing stage implementations after verifying equivalent calls.

```swift
struct StructuralEngine {
    func compile(_ request: CompileInput) throws -> CompileOutcome
    func export(_ compilation: Compilation, to target: MathMLPolicy) throws -> StructuralOutcome
}

struct NativeEngine {
    func withLayout<Result>(
        _ compilation: Compilation, using options: LayoutOptions,
        _ body: (LayoutSession) throws -> Result
    ) throws -> LayoutOutcome<Result>
}

struct LayoutSession {
    var displayList: DisplayList { get }
    func render(_ request: PhysicalOutputRequest) throws -> RenderOutcome
}
```

`CompileInput` carries document identity/revision, exact text bytes at the source boundary, inline/display mode, the explicit input/profile selection and resource budgets. A successful opaque `Compilation` wraps the existing validated ordinary document or the live authenticated text/macro result, with the original selection, registry identity, budgets and inspection. It is reusable for structural exports and for each native backend. XML and Typst will supply independent typed policy sets when admitted. A single compilation can be exported to multiple installed targets without reparsing. Structural rendering policies can report an unsupported node without losing the compilation.

`LayoutOptions` carries backend, versioned layout policy, size, overflow and verified packaged or supplied resources. A synchronous layout session allows several PDF/PNG requests while the creating thread owns native resources. Changing layout point size needs a new layout. Multiple physical formats and raster densities may reuse one layout. A display list may escape as an immutable snapshot. A session implementation must prevent live handles from escaping or validate their active lease on each render, with no native handles in the resulting bytes or receipts. OpenType mixed runs keep exact face identity and source-cluster ownership. Actor/executor hops require a new valid lease. Preserve cancellation checkpoints before publication and cleanup on all outcomes, including original diagnostic plus cleanup context. Concurrent calls use request-local macro, work and font state. Negative-then-positive and cancellation-then-success requests on the same engine are mandatory controls. Signature names, generic lifetime design and minimum viable supported Apple surfaces remain subject to architecture review.

## Open decisions

1. Review the portable SHA-256 strategy and dependency licensing. Prefer a byte-equivalence adapter with explicitly pinned implementation and lockfile if Swift Crypto is chosen. Prove Linux closure before labeling a product portable.
2. Approve the scope of the later common-layout target and decide whether the display-list API warrants a separate model module. SM02 uses existing ownership and wire contracts.
3. Review native session lifetime enforcement and whether the native layout snapshot needs an independent, reauthenticated drawing path. Supplier fonts must still exactly match supported closures during migration.
4. Confirm ownership and authorization for Apache 2.0 distribution of original donor Swift, third-party notices and bundle contents before any public release. See the migration and evidence plan.
