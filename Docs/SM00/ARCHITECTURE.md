# Swift Math Engine target architecture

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

The [SM00-R decision record](DECISIONS.md) gives the accepted conditions for this architecture. The diagram shows data flow. See the [platform and tooling matrix](PLATFORMS.md) for consumer closures and execution requirements. [ProductGraph.json](ProductGraph.json) records SwiftPM dependency direction and each product's transitive closure. The [SM01 bootstrap sketch](Package.SM01.proposed.swift.txt) and the [SM02 product sketch](Package.proposed.swift.txt) are inactive. Import modules keep their donor names for the equivalence baseline. Product aliases do not change Swift import names. Host-specific products are declared only on macOS until a supported destination host is qualified. Development targets and standalone Lab entry points are recorded separately in [DonorTargets.json](DonorTargets.json).

| Decision | Proposed boundary |
|---|---|
| AD-01 Input and authority | KaTeX 0.19.1 source and registry policies are explicit. Carry exact UTF-8, source keys/revisions, spans, expansion sites and contributors into immutable notation. Plain validated input, live compiled authority and decodable inspection are distinct. Inspection can be recompiled or separately validated for interchange and cannot issue live compiler authority. Keep ARCH-03 sequencing for another notation frontend. |
| AD-02 IR and display lists | Keep value types and validation in the Foundation-only donor model initially. Expose notation and display-list products that share it. Display outputs record operations, node ownership, coordinates, resources and producer policy. Resource identities are values. Physical handles live with the renderer or provider. IR splitting and wire schema changes require a later review. |
| AD-03 Structural products | Compose TeX and MathML in `SwiftMathStructural`. It imports neither the layout nor Apple/native resource graph. The catalog bundles logical JSON and historical card metadata. In SM01, SwiftMathDigest qualifies SHA-256 with CryptoKit on Apple platforms and pinned Apple Swift Crypto on Linux. SM02 wires the catalog, font data, OpenType resources and Apple fonts through the boundary. The structural closure excludes physical fonts and layout. An external structural client must qualify Swift Foundation, bundle loading and import closure after production migration. |
| AD-04 Two backend policies | The donor's KaTeX and OpenType algorithms are distinct but share a physical contract and a module. Preserve that module in SM02. Supply independent backend entry points and explicit provider/closure selection, with no fallback from either route into the other. Post-equivalence target split requires moving shared geometry and errors such as Ink and Unsupported into a common layout target. Keep both the shared layout module and the model intact through SM03. The later dependency edges are in ProductGraph.json. |
| AD-05 Native and UI | Keep Apple font preparation, Quartz and ImageIO in macOS products. The CoreText-bearing native contracts stay outside structural consumers. SwiftUI depends on display-list drawing and remains opt-in. Lab is an internal macOS consumer and reference browser, with no ownership of compiler or renderer semantics. |
| AD-06 Adapter admission | Existing MathML target IDs and distinctions between Core and broader Presentation stay explicit. Plan XML as a separately versioned notation interchange using IDs, scopes and provenance references. Plan Typst as a supported-subset source translation with escaping and explicit loss/refusal. Plan SVG as display-list serialization using verified glyph outlines and explicit viewbox/clip/color policies. Each gets its own product only when implemented and qualified. |
| AD-07 Versioning and defaults | Keep ordinary input, inline, established OpenType profile when selected, and the donor's required explicit output. Treat historical profiles, caps, source/resource pins, diagnostics and serialized producer IDs as data to conserve. A package/module rename alone gives no authority to rewrite them. OpenType as a new default is a separate decision after equivalence. |

## Sealed public entry points

| Existing surface | SM02 conservation and proposed consumer route |
|---|---|
| MathEngine in RhoeMath | Retain its injected compiler, preparation, layout and exporter protocols and explicit unavailability outcomes for missing providers. Preserve synchronization assumptions. Build the structural facade using the existing compiler and exporter while retaining the injected engine's default construction. |
| TeX compiler and validated notation | One grammar (ADR 0001): macro expansion runs before parsing, and the compiler returns validated notation for math, text and macros alike. Conserve inspection/recompile boundaries and exact profile identities. |
| CoreExporter | Preserve export with CoreTarget policy and producer revision. Expose the same outcomes from the portable structural composition, including bounded Presentation behavior and Core gaps. |
| HeadlessEngine and HeadlessRequest | Keep render; since ADR 0001 there are no separate shared-execution or shared-presentation entry points. The SwiftMathNative product spelling is a migration alias to RhoeMathHeadless. Preserve request validation, cancellation, shared execution and error mapping. The existing request defaults remain ordinary math, inline, 20-point content, 2-point padding, black foreground, clear background, 16,777,216 maximum pixels, existing EngineBudgets and established OpenType selection if requested. Output remains explicit. |
| QuartzRenderer, QuartzPDF and SwiftUI views | Preserve the drawing and viewport contracts, PDF and PNG bytes, and opt-in view behavior. Physical render requests can share one layout session and select a raster density or format within supported policies. |

## Proposed consumer surface

These signatures describe capability and ownership. SM02 preserves the existing APIs and test entry points. It can compose the structural facade out of verified existing stage calls. The future shared-Compilation native facade is a separately admitted API and may coexist with the preserved HeadlessEngine alias.

```swift
struct StructuralEngine {
    func compile(_ request: CompileInput) throws -> CompileOutcome
    func export(_ compilation: Compilation, to target: MathMLPolicy) throws -> StructuralOutcome
}

struct NativeEngine {
    func withLayout<Result>(
        _ compilation: Compilation, using options: LayoutOptions,
        _ body: (borrowing LayoutSession) throws -> Result
    ) throws -> LayoutOutcome<Result>
}

struct LayoutSession: ~Copyable {
    var displayList: DisplayList { get }
    func render(_ request: PhysicalOutputRequest) throws -> RenderOutcome
}
```

`CompileInput` carries document identity/revision, exact text bytes at the source boundary, inline/display mode, the explicit input/profile selection and resource budgets. A successful opaque `Compilation` wraps the existing validated ordinary document or the live authenticated text/macro result, with the original selection, registry identity, budgets and inspection. It is reusable for structural exports and for each native backend. XML and Typst will supply independent typed policy sets when admitted. A single compilation can be exported to multiple installed targets without reparsing. Structural rendering policies can report an unsupported node without losing the compilation.

`LayoutOptions` carries backend, versioned layout policy, size, overflow and verified packaged or supplied resources. A synchronous layout session allows several PDF/PNG requests while the creating thread owns native resources. Changing layout point size needs a new layout. Multiple physical formats and raster densities may reuse one layout. A display list may escape as an immutable snapshot. Use a synchronous nonescaping callback and a borrowed, noncopyable session where the admitted compiler supports it. Keep handles private and validate lease activity, current thread and resource ownership before every native operation. Invalidate on every callback exit, then release the resources. Only immutable snapshots and artifact bytes may escape. Cross-thread and post-closure rendering are invalid. OpenType mixed runs keep exact face identity and source-cluster ownership. A different thread must open a new valid session from authorized input with its own resources. Preserve cancellation checkpoints before publication and cleanup on all outcomes, including original diagnostic plus cleanup context. Concurrent calls use request-local macro, work and font state. Negative-then-positive and cancellation-then-success requests on the same engine are mandatory controls. The facade review must prove callable lifetime restrictions with positive and negative controls. Compile-fail witnesses cover the supported nonescape and ownership constraints. Runtime controls cover wrong-thread calls, expired leases and cleanup on success, throw and cancellation. No escape hatch may return a live handle.

## Decisions carried into implementation

1. SM01 selects and pins the exact Swift Crypto release, inventories its license closure and qualifies byte equivalence. SM02 applies the digest boundary in the four named production modules. SM03 qualifies the migrated external structural client.
2. After SM03, review the common-layout and separate display-list/model target boundaries before extracting them.
3. The future native facade must prove session lifetime restrictions. Any reauthenticated drawing from a display-list snapshot requires independent review. Supplier fonts continue to match exact supported closures.
4. Before changing public visibility, confirm rights and notices, then review repository history separately. See the [migration and evidence plan](MIGRATION.md#redistribution-review).
