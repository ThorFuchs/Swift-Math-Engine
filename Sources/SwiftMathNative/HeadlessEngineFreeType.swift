import Foundation
#if !canImport(SwiftMathAppleFonts)
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML
import SwiftMathFreeType

/// Draws TeX formulas as SVG, PDF or PNG, or converts them to MathML.
///
/// ```swift
/// let request = HeadlessRequest(tex: #"\int_0^1 x^2\,dx"#, mode: .display,
///                               output: .png(.kaTeXFonts, pixelsPerPoint: 2))
/// let result = try HeadlessEngine().render(request)
/// try result.data.write(to: url)
/// ```
///
/// A render runs synchronously on the calling thread. The fonts it opens stay
/// bound to that thread and are reused by later renders there.
///
/// On Linux it draws with FreeType, HarfBuzz and Cairo. It reads the same
/// pinned fonts as Core Text and draws the same layouts.
public struct HeadlessEngine: Sendable {
    /// Where the `openType` backend reads its STIX Two fonts from.
    public let openTypeResources: HeadlessOpenTypeResources
    /// An engine that reads STIX Two from `openTypeResources`.
    public init(openTypeResources: HeadlessOpenTypeResources = .packaged) {
        self.openTypeResources = openTypeResources
    }

    func renderSource(_ request: HeadlessRequest) throws -> HeadlessResult {
        try cancelled()
        guard !request.documentID.isEmpty, request.documentID.utf8.count <= 1024,
              request.pointSize.isFinite, (1...512).contains(request.pointSize),
              request.padding.isFinite, (0...1024).contains(request.padding),
              request.foreground.isValid, request.background.isValid,
              (1...67_108_864).contains(request.maxPixels) else {
            throw HeadlessFailure(.request, "Invalid document identity, size, color, padding or pixel limit")
        }
        if case .pdf = request.output, request.background.alpha != 0 {
            throw HeadlessFailure(.request, "PDF background color is not supported by this selection")
        }
        if case .png(_, let scale) = request.output, !scale.isFinite || scale <= 0 || scale > 8 {
            throw HeadlessFailure(.request, "PNG pixels-per-point must be finite and in (0, 8]")
        }
        guard case .packaged = openTypeResources else {
            throw HeadlessFailure(.resources, "Supplied OpenType fonts are not yet supported on this platform")
        }
        try stage(.request) { try request.budgets.validate() }
        if case .presentationMathML = request.output { return try mathML(request) }

        let backend: FreeTypeEngine.Backend, output: FreeTypeEngine.Output, selected: HeadlessBackend
        switch request.output {
        case .svg(let b): selected = b; output = .svg
        case .pdf(let b): selected = b; output = .pdf
        case .png(let b, let scale): selected = b; output = .png(pixelsPerPoint: scale)
        case .presentationMathML: throw HeadlessFailure(.request, "Native backend was not selected")
        }
        switch selected { case .kaTeXFonts: backend = .kaTeXFonts; case .openType: backend = .openType; case .ibmPlex: backend = .ibmPlex }
        let engine = try Self.threadEngine()
        let f = request.foreground, b = request.background
        let rendered: (layout: LayoutResult, outputs: [FreeTypeEngine.Rendered])
        do {
            rendered = try engine.renderWithLayout(request.source, mode: request.mode == .inline ? .inline : .display,
                backend: backend, outputs: [output], pointSize: request.pointSize, padding: request.padding,
                color: (f.red, f.green, f.blue, f.alpha), background: (b.red, b.green, b.blue, b.alpha),
                maxPixels: request.maxPixels, documentID: request.documentID, revision: request.revision, budgets: request.budgets,
                options: request.options)
        } catch let failure as FreeTypeEngine.Failure {
            throw HeadlessFailure(HeadlessStage(rawValue: failure.stage.rawValue) ?? .drawing, failure.message, diagnostics: failure.diagnostics)
        }
        try cancelled()
        guard let drawn = rendered.outputs.first else { throw HeadlessFailure(.drawing, "No output was drawn") }
        let list = rendered.layout.displayList
        let pixels: (Int, Int)?
        if case .png(_, let scale) = request.output {
            pixels = (Int(ceil(drawn.width * scale)), Int(ceil(drawn.height * scale)))
        } else { pixels = nil }
        let frame = HeadlessViewport(width: drawn.width, height: drawn.height, baselineX: drawn.baselineX, baselineY: drawn.baseline, pixelWidth: pixels?.0, pixelHeight: pixels?.1)
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySourceShared() }
        return HeadlessResult(data: drawn.data, mediaType: drawn.mediaType, stylesheet: nil,
            sourceDocument: rendered.layout.request.notation.draft.sources.primary, sourceProfile: .katex0191,
            registry: registry.identity, compilerProducer: TeXCompiler(registry: registry).producerRevision,
            backend: selected, layoutProfile: list.profile, layoutProducer: list.producer,
            rendererRevision: FreeTypeEngine.revision, fontResources: list.resources.fonts, metrics: list.metrics,
            viewport: frame, mathMLTarget: nil, mathMLProducer: nil, nativeLayout: rendered.layout)
    }

    /// Renders the request and writes the output to a file URL. The file is
    /// written atomically after the render has finished, so a failed render
    /// leaves no partial file.
    @discardableResult public func write(_ request: HeadlessRequest, to url: URL) throws -> HeadlessResult {
        guard url.isFileURL else { throw HeadlessFailure(.output, "A file URL is required") }
        let result = try render(request)
        try cancelled()
        try stage(.output) { try result.data.write(to: url, options: .atomic) }
        return result
    }

    private func mathML(_ request: HeadlessRequest) throws -> HeadlessResult {
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySourceShared() }
        let source = SourceDocument(key: .init(documentID: request.documentID, revision: request.revision),
                                    text: request.source, profile: .katex0191)
        let compileRequest = try stage(.source) {
            try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                               mode: request.mode == .inline ? .inline : .display, budgets: request.budgets,
                               options: request.options)
        }
        let compiler = TeXCompiler(registry: registry)
        let document: ValidatedNotationDocument
        switch try stage(.source, { try MathEngine(compiler: compiler).compile(compileRequest) }) {
        case .completed(.compiled(let value)): document = value
        case .completed(.rejected(let diagnostics)), .unavailable(let diagnostics):
            throw HeadlessFailure(.source, "Source compilation failed", diagnostics: diagnostics)
        case .completed(.notRun): throw HeadlessFailure(.source, "Compiler did not run")
        }
        try cancelled()
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
        switch try stage(.mathML, { try MathEngine(exporter: exporter).export(document, target: .presentationW23) }) {
        case .exported(let bundle):
            return HeadlessResult(data: Data((request.options.provenance ? bundle.markup : CoreExporter.slim(bundle.markup)).utf8), mediaType: "application/mathml+xml", stylesheet: bundle.css,
                sourceDocument: bundle.notation.draft.sources.primary, sourceProfile: .katex0191, registry: registry.identity,
                compilerProducer: compiler.producerRevision, backend: nil, layoutProfile: nil, layoutProducer: nil,
                rendererRevision: nil, fontResources: bundle.resourceDependencies, metrics: nil, viewport: nil,
                mathMLTarget: bundle.coreSnapshot, mathMLProducer: bundle.stylesheetRevision, nativeLayout: nil)
        case .unavailable(let d), .unsupported(let d), .failed(let d):
            throw HeadlessFailure(.mathML, "MathML export did not complete", diagnostics: d)
        }
    }

    private static let engineKey = "SwiftMathNative.FreeTypeEngine"
    /// The calling thread's engine; FreeType owners are bound to their creating thread.
    private static func threadEngine() throws -> FreeTypeEngine {
        let storage = Thread.current.threadDictionary
        if let engine = storage[engineKey] as? FreeTypeEngine { return engine }
        let engine = try stage(.resources) { try FreeTypeEngine() }
        storage[engineKey] = engine
        return engine
    }

    private func cancelled() throws { if withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) { throw HeadlessFailure(.cancelled, "Request cancelled") } }
    private func stage<T>(_ stage: HeadlessStage, _ body: () throws -> T) throws -> T { try Self.stage(stage, body) }
    private static func stage<T>(_ stage: HeadlessStage, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let failure as HeadlessFailure { throw failure }
        catch { throw HeadlessFailure(stage, String(describing: error)) }
    }
}
#endif
