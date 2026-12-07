# SM07.1 public API foundation

> **Current RC1 scope:** macOS, iOS/iPadOS and Linux. WASI is deferred under [CT-D10](../CT-D10/README.md); the WASI observations below are retained as historical evidence.

> **Current Linux physical output:** SVG, PNG and PDF are available through the shared display list; see [SM06.2](../SM06.2/README.md). Historical notes below describe their original implementation stages.

This is an isolated development increment based on the SM05.1 compositional branch; it is not release admission or a claim of full KaTeX compatibility.

```swift
import SwiftMathEngine
let engine = MathEngine()
let compiled = try engine.compile(#"\def\f#1{\frac{#1}{2}}\f{x}"#)
let mathML = try engine.presentationMathML(compiled)
print(mathML.markup)
// Preserve mathML.stylesheet where the Presentation policy requires it.
```

`CompiledMath` retains the live authenticated result, rather than a decodable AST. Macro definitions in source are enabled by default and are request-local. Set `MathCompileOptions.macros = .disabled` to select the existing non-macro compiler. Caller definitions can be supplied as a `MathMacroSet`; each declaration is a separately identified source document as described below. Source ranges are half-open UTF-8 byte offsets with document identity and revision. MathML Core is explicitly selected with `mathMLCore` and can return an unsupported error; it never falls back to Presentation.

On supported Apple platforms, `pdf` and `png` use the existing native owners and renderers. `withLayout` accepts an explicit output list, performs one layout and produces immutable output snapshots while the native owner is valid; the callback receives only data/metrics after owner cleanup. The returned font identities expose selected binary digests. Both KaTeX and OpenType profiles use the existing pinned resources. A supplied `MathFontProvider` provides bytes but the existing renderer still enforces the pinned STIX identities; arbitrary custom math fonts are not yet supported. No network download, system-font installation or silent fallback occurs. SVG is available through the scoped Apple physical route; non-Apple physical rendering remains unavailable. See `Docs/SM06.1/README.md` for the portable serializer and outline-resolution boundary.

```swift
var options = MathLayoutOptions()
options.profile = .openTypeMath
let outputs = try engine.withLayout(compiled, options: options,
                                    outputs: [.pdf, .png(pixelsPerPoint: 2)]) { $0 }
```

`SwiftMathUI` wraps the existing `RhoeMathSwiftUI` view and takes `CompiledMath`; it does not parse in `body`. Its current implementation prepares a PDF synchronously during initialization and supplies an accessibility label. Automatic Dynamic Type adaptation and a complete live accessibility/appearance qualification remain future work.

```swift
import SwiftMathUI
MathView(expression: compiled)
```

The `swift-math` executable supports `check`, `render --format mathml`, `render --format svg`, and `version`; input defaults to stdin and `-o` selects a file. Rendering writes MathML to stdout or the selected file. Presentation CSS is separately returned by the library; use `--stylesheet PATH` to save it from the CLI. Diagnostics and stylesheet notices go to stderr. Unknown output formats are explicitly unavailable. CLI input uses the existing 65,536-byte default bound.

```sh
printf '%s' '\frac{1}{\sqrt{x}}' | swift-math render - --format mathml --stylesheet math.css
swift-math check formula.tex
swift-math version
```

`Examples/SwiftMathConsumer` is an independent SwiftPM package importing only `SwiftMathEngine`. `Examples/WASIConsumer` additionally uses the existing public bootstrap fixture verifier to exercise SHA-256, resources, macro compilation and Presentation MathML on WASI. Exact runtime and platform results must be reported separately from this source document.

## Local development results

On the local macOS ARM64 host, the focused public API, SwiftUI, native rendering and macro regression selection passed 72 XCTest methods. The separate SwiftPM consumer built and executed with only `import SwiftMathEngine`. The CLI produced MathML and a separate CSS file; `check` accepted `x+1` and rejected `x^` with `invalidSyntax` and exit 2.

The official Swift 6.4.2 compiler and matching WASI SDK built the separate WASI consumer. With WasmKit 0.3.1 and the build resource directory explicitly preopened, the isolated SHA-256 and sentinel-resource controls passed. The compilation, macro and MathML controls trapped in the WASI/Swift runtime on this host; their root cause is not established and they are not passing results. The default `swift run` attempt also lacked the required resource preopen. A Linux execution was not performed. These local runs are development evidence, not hosted qualification or release admission.

## SM07.1.1 development findings

The SM07.1.1 baseline did not accept caller definitions; SM07.1.2 adds them through separately authenticated source documents as described below.

The SM07.1.1 public W24 selection refused the tested Core export for both macro and plain compilation. SM07.1.3 adds the separate bounded Core policy described below.

The font provider is an application-supplied byte source, with no network or installation behavior. Today its OpenType inputs must match the pinned STIX identities; KaTeX replacement bytes are unsupported. Future arbitrary fonts require an explicit identity and validation/fallback contract through the existing resource provider, not an implicit system lookup. Existing bundled fonts, metrics and notices remain unchanged.

The external consumer also constructs `MathView` from the already compiled expression on macOS, using the new `SwiftMathUI` import. The existing `SwiftMathSwiftUI` product remains available.

With the matching official Swift 6.4.2 WASI compiler/SDK and WasmKit 0.3.1, the isolated SHA-256, resource, source-document, W24 registry, compile-request and compiler-construction controls exited successfully. A plain `TeXCompiler` call printed its successful-compilation marker but the process exited with a trap in `__stdio_exit`; it is not a passing runtime test. The macro-enabled public compile trapped in generic metadata/allocation while constructing authenticated notation, with `OperatorDelimiterContract.validate` present in that stack. These finite observations do not establish the root cause or rule out earlier corruption; macro expansion and MathML output are not qualified on WASI.

The local SM07.1.1 macOS regression selection passed 78 XCTest methods: eight public-engine, three CLI, one SwiftUI, five structural, 55 TeX, three headless and three foundation tests. The standalone SwiftPM consumer built and executed with the new SwiftUI example. The suite exercises source-macro request isolation, recursion budgets, retained Presentation/PDF/PNG and scoped multi-output reuse, explicit Core refusal, and CLI input/output and failure codes. That earlier run predates caller-supplied macro sets.


## SM07.1.2 caller macro sources

```swift
import SwiftMathEngine
var options = MathCompileOptions()
options.macroSet = MathMacroSet([
    MathMacroDefinition(source: #"\def\square#1{#1^2}"#,
                        documentID: "caller.square", revision: 1)
])
let engine = MathEngine()
let compiled = try engine.compile(#"\sqrt{\square{x}}"#, options: options)
let presentation = try engine.presentationMathML(compiled)
```

Each immutable definition supplies its exact original UTF-8 declaration, document ID and revision. The current input contract admits **one `\def` declaration per definition source**, including the existing parser's parameter and delimiter forms; the declaration must start at the beginning of its source, and other declaration forms as caller inputs are rejected. The compiler scans and validates each definition before parsing the primary expression, records its actual token identities and source ranges, and installs it into the existing request-local macro namespace. The primary source and its Presentation MathML source annotation remain unchanged. Definition diagnostics identify the definition document; failed macro expansion carries the real invocation and definition spans when available.

Caller names are byte-exact and duplicates within a set are rejected. Distinct source identities, including the primary identity, are required. Caller definitions shadow the compiler's expandable builtins and commands, matching the existing authored-before-builtin lookup. An expression's own `\def` or `\renewcommand` can replace a caller definition according to the existing namespace and group-scope rules; `\newcommand` rejects an already-defined name. Definitions and all subsequent assignments are request-local. The existing source-byte, token, expansion and depth budgets apply to the combined source archive and expansion. Invalid syntax and invalid parameter references in parameterized definitions are rejected; recursion is bounded by the existing expansion limits. Passing a nonempty macro set with macro mode disabled is an error. This is the existing selected macro subset, not a claim of full KaTeX macro compatibility.

## Core and WASI status

Before SM07.1.3, `x+1` with either public W24 compiler selection followed by `mathMLCore` returned `unsupported` and `resourceMismatch`: `Core target requires its exact released source selection`. The historical `candidate2025` selection deliberately excludes W24, and the public W26 Presentation policy also admits only Presentation output. The lower-level first-slice Core route uses a different registry and source selection. SM07.1.3 introduces a separate explicit W24 Core policy; it retains the exact authenticated W24 compilation and registry rather than substituting or recompiling a first-slice document.

The preceding WASI diagnosis remains unresolved. The earlier proposal to repeat those cases is superseded by CT-D10 and is not current RC1 work. The observations do not establish that the trap has been fixed or that WASI compilation is supported.

On the local macOS development host, the SM07.1.2 macro, public API, CLI, structural, TeX, native and foundation selection passed 86 XCTest methods. After the final diagnostic-path adjustment, the seven caller-macro tests, the separate provenance test and the existing lower-level Core example were rerun successfully. The independent `SwiftMathMacroConsumer` executable, which imports only `SwiftMathEngine`, built and printed `Caller macro consumer passed`. Linux, iOS and WASI execution were not performed for this increment.


## SM07.1.3 public MathML Core

```swift
let engine = MathEngine()
let compiled = try engine.compile(#"\frac{x}{\sqrt{2}}"#)
let core = try engine.mathMLCore(compiled)
let presentation = try engine.presentationMathML(compiled)
```

The facade selects `CorePresentationPolicy.coreW24` with the existing `candidate2025` target and direct exporter. The new policy verifies the W24 registry, profile, producer and notation schema, and accepts only the existing plain W24 or live authenticated V15 compilation. It retains the original source annotation and emits no Presentation stylesheet. The initial finite policy supports direct ordinary atoms, rows, groups, ordinary fractions, radicals and side scripts. Other intents—including font styling, text, generalized fractions, delimiters, operators and tables—return explicit `unsupportedFeature` diagnostics until separately implemented for this policy. Such refusals do not claim that MathML Core can never represent the mathematical expression. Resource identity mismatches remain `resourceMismatch`; malformed TeX remains a compilation error. The historical Core and Presentation policies retain their existing selectors and do not silently relabel each other's output.

The ordinary first-slice lower-level Core checks and the public cases are separate tests. The historical M05 feature Core suite also requires its own fresh `RHOE_M05_EVIDENCE_DIR`; it was not run successfully in this increment because that directory was not configured. This is not a full MathML Core or product qualification claim.

The local SM07.1.3 development regression selection passed 90 XCTest methods and eight Swift Testing Core checks; after the final byte-exact symbol check, the three public Core tests and the registry-policy test passed again. The separate engine-only macro/Core consumer built and ran. The M05 feature Core suite was also attempted but its seven tests failed at setup because the required fresh `RHOE_M05_EVIDENCE_DIR` was not configured; their feature assertions were not reached.

A separate WASI diagnostic using Swift 6.4.2, its matching WASI SDK and WasmKit 0.3.1 built successfully. SHA-256, resources, request creation and compiler construction controls exited successfully. Plain compilation reached its success marker, then the process trapped in `__stdio_exit`. One macro diagnostic trapped during authenticated notation validation in Swift metadata machinery; a later independently recorded macro run produced no output for over two minutes and was terminated. Its exit is not a semantic result. Both sets of symbolized traces and hashes are preserved in the private work area. These observations do not establish the root cause or WASI compiler support.
