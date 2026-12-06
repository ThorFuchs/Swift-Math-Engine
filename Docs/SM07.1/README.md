# SM07.1 public API foundation

This is an isolated development increment based on the SM05.1 compositional branch; it is not release admission or a claim of full KaTeX compatibility.

```swift
import SwiftMathEngine
let engine = MathEngine()
let compiled = try engine.compile(#"\def\f#1{\frac{#1}{2}}\f{x}"#)
let mathML = try engine.presentationMathML(compiled)
print(mathML.markup)
// Preserve mathML.stylesheet where the Presentation policy requires it.
```

`CompiledMath` retains the live authenticated result, rather than a decodable AST. Macro definitions in source are enabled by default and are request-local. Set `MathCompileOptions.macros = .disabled` to select the existing non-macro compiler. Supplying an external macro dictionary is not yet implemented. Source ranges are half-open UTF-8 byte offsets with document identity and revision. MathML Core is explicitly selected with `mathMLCore` and can return an unsupported error; it never falls back to Presentation.

On supported Apple platforms, `pdf` and `png` use the existing native owners and renderers. `withLayout` accepts an explicit output list, performs one layout and produces immutable output snapshots while the native owner is valid; the callback receives only data/metrics after owner cleanup. The returned font identities expose selected binary digests. Both KaTeX and OpenType profiles use the existing pinned resources. A supplied `MathFontProvider` provides bytes but the existing renderer still enforces the pinned STIX identities; arbitrary custom math fonts are not yet supported. No network download, system-font installation or silent fallback occurs. SVG and non-Apple physical rendering report unavailability.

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

The `swift-math` executable supports `check`, `render --format mathml`, and `version`; input defaults to stdin and `-o` selects a file. Rendering writes MathML to stdout or the selected file. Presentation CSS is separately returned by the library; use `--stylesheet PATH` to save it from the CLI. Diagnostics and stylesheet notices go to stderr. Unknown output formats are explicitly unavailable. CLI input uses the existing 65,536-byte default bound.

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

The public options currently select request-local source macros or disable macros; they do not yet accept a caller-supplied macro set. The authenticated macro request rejects auxiliary definition sources and its token tape is tied to the primary document. A provenance-aware extension must admit and budget definition sources, retain their separate source identities in traces, and define caller/builtin and source-definition precedence, duplicates and validation. Prefixing definitions to the expression would change the authenticated primary source and its MathML source annotation, so it is not used as a substitute.

The current public W24 selection explicitly refuses the tested Core export for both macro and plain compilation; the Core method exists but no successful public Core example is established here. Presentation export remains available.

The font provider is an application-supplied byte source, with no network or installation behavior. Today its OpenType inputs must match the pinned STIX identities; KaTeX replacement bytes are unsupported. Future arbitrary fonts require an explicit identity and validation/fallback contract through the existing resource provider, not an implicit system lookup. Existing bundled fonts, metrics and notices remain unchanged.

The external consumer also constructs `MathView` from the already compiled expression on macOS, using the new `SwiftMathUI` import. The existing `SwiftMathSwiftUI` product remains available.

With the matching official Swift 6.4.2 WASI compiler/SDK and WasmKit 0.3.1, the isolated SHA-256, resource, source-document, W24 registry, compile-request and compiler-construction controls exited successfully. A plain `TeXCompiler` call printed its successful-compilation marker but the process exited with a trap in `__stdio_exit`; it is not a passing runtime test. The macro-enabled public compile trapped in generic metadata/allocation while constructing authenticated notation, with `OperatorDelimiterContract.validate` present in that stack. These finite observations do not establish the root cause or rule out earlier corruption; macro expansion and MathML output are not qualified on WASI.

The local SM07.1.1 macOS regression selection passed 78 XCTest methods: eight public-engine, three CLI, one SwiftUI, five structural, 55 TeX, three headless and three foundation tests. The standalone SwiftPM consumer built and executed with the new SwiftUI example. The suite exercises source-macro request isolation, recursion budgets, retained Presentation/PDF/PNG and scoped multi-output reuse, explicit Core refusal, and CLI input/output and failure codes. It does not exercise a caller-supplied macro set because that contract remains unimplemented.
