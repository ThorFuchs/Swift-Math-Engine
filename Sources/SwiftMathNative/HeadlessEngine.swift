import Foundation
#if canImport(SwiftMathAppleFonts)
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML
import SwiftMathAppleFonts
import SwiftMathLayout
import SwiftMathQuartz
import SwiftMathOpenTypeResources
import SwiftMathNativeContracts
import SwiftMathSVG

// Internal, per-engine test instrumentation. Production callers cannot select it.
struct HeadlessTestHooks: Sendable {
    var wrapDrawingFonts: (@Sendable (any NativeFontAccess) -> any NativeFontAccess)?
    var beforePublication: (@Sendable () -> Void)?
    var ownerClosed: (@Sendable (Bool) -> Void)?
}

// Close exactly once. If both work and cleanup fail, retain the original stage
// and diagnostics while making the cleanup failure visible to the caller.
func withHeadlessResource<Value>(_ work: () throws -> Value, close: () throws -> Void) throws -> Value {
    let value: Value
    do {
        value = try work()
    } catch {
        let original = error
        do { try close() } catch {
            let detail = "Resource cleanup failed: \(error)"
            if let failure = original as? HeadlessFailure {
                throw HeadlessFailure(failure.stage, "\(failure.message); \(detail)", diagnostics: failure.diagnostics)
            }
            throw HeadlessFailure(.resources, "Operation failed: \(original); \(detail)")
        }
        throw original
    }
    do { try close() } catch { throw HeadlessFailure(.resources, "Resource cleanup failed: \(error)") }
    return value
}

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
/// On Apple platforms it draws with Core Text and Quartz.
public struct HeadlessEngine: Sendable {
    /// Where the `openType` backend reads its STIX Two fonts from.
    public let openTypeResources: HeadlessOpenTypeResources
    private let testHooks: HeadlessTestHooks?
    /// An engine that reads STIX Two from `openTypeResources`.
    public init(openTypeResources: HeadlessOpenTypeResources = .packaged) {
        self.openTypeResources = openTypeResources
        self.testHooks = nil
    }
    init(openTypeResources: HeadlessOpenTypeResources = .packaged, testHooks: HeadlessTestHooks) {
        self.openTypeResources = openTypeResources
        self.testHooks = testHooks
    }

    /// One render of the request's source; `render` adds the error fallback.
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
        try stage(.request) { try request.budgets.validate() }
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySourceShared() }
        let profile: SourceProfile = .katex0191
        let source = SourceDocument(key: .init(documentID: request.documentID, revision: request.revision),
                                    text: request.source, profile: profile)
        let compileRequest = try stage(.source) {
            try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                               mode: request.mode == .inline ? .inline : .display, budgets: request.budgets,
                               options: request.options)
        }
        let compiler = TeXCompiler(registry: registry)
        try cancelled()
        let availability = try stage(.source) { try MathEngine(compiler: compiler).compile(compileRequest) }
        let document: ValidatedNotationDocument
        switch availability {
        case .completed(.compiled(let value)): document = value
        case .completed(.rejected(let diagnostics)), .unavailable(let diagnostics):
            throw HeadlessFailure(.source, "Source compilation failed", diagnostics: diagnostics)
        case .completed(.notRun): throw HeadlessFailure(.source, "Compiler did not run")
        }
        try cancelled()
        if case .presentationMathML = request.output {
            let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
            let outcome = try stage(.mathML) { try MathEngine(exporter: exporter).export(document, target: .presentationW23) }
            testHooks?.beforePublication?()
            try cancelled()
            return try mathMLResult(outcome, profile: profile, registry: registry.identity, producer: compiler.producerRevision, provenance: request.options.provenance)
        }
        switch backend(request.output) {
        case .kaTeXFonts: return try mathKaTeX(document, request, registry, compiler.producerRevision)
        case .openType, .ibmPlex: return try mathOpenType(document, request, registry, compiler.producerRevision)
        case nil: throw HeadlessFailure(.request, "Native backend was not selected")
        }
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

    private func mathKaTeX(_ document: ValidatedNotationDocument, _ request: HeadlessRequest,
                           _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let owner = try stage(.resources) { try kaTeXOwner(registry) }
        // One layout for every formula, with or without text (ADR 0001, phase B).
        return try withHeadlessResource({
            try requirePrepared(stage(.resources) { try owner.prepare(.init(profile: .rhoeTeXW24, resources: owner.closure)) })
            let spaces = try stage(.resources) { try owner.prepareSharedV12TextSpaces() }
            let layout = try requireLayout(stage(.layout) {
                try KaTeXLayout(metrics: owner.metrics).layoutWithText(document, spaces: spaces, nominalSize: DrawingPoints(request.pointSize))
            })
            try cancelled()
            return try nativeResult(layout, fonts: owner, request: request, profile: .katex0191, registry: registry.identity, producer: producer)
        }, close: { try closeOwner(owner) })
    }

    /// One layout for every formula (ADR 0001, phase B). The text faces are
    /// opened only when the formula has text; without text the same layout
    /// draws with the math face alone, which gives the same display list.
    private func mathOpenType(_ document: ValidatedNotationDocument, _ request: HeadlessRequest,
                              _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        if document.draft.nodes.contains(where: { $0.textIntent != nil }) {
            return try sharedOpenTypeText(document, profile: .openTypeSharedText, request, registry, producer)
        }
        return try sharedOpenTypeMath(document, request, registry, producer)
    }

    /// The one OpenType layout with the math face alone.
    private func sharedOpenTypeMath(_ document: ValidatedNotationDocument, _ request: HeadlessRequest,
                                    _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let selected: LayoutProfile = .openTypeSharedText
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().project(document, profile: selected) }
        let face = try requireMathFace(request.output)
        let data = try openTypeMathData(face: face)
        let owner = try stage(.resources) {
            let identity: OpenTypeMathResourceIdentity = try .packaged(face)
            let accents = try OpenTypeMathResources.accentRolesData(face)
            let decorations = try OpenTypeMathResources.decorationRolesData(face)
            return try OpenTypeFontProvider(data: data, identity: identity, profile: selected,
                                            physicalRoleData: accents, decorationRoleData: decorations)
        }
        return try withHeadlessResource({
            try owner.performNotation(token: .init(id: request.documentID, generation: request.revision), notation: document,
                                      profile: selected, nominalSize: DrawingPoints(request.pointSize)) { current, layoutRequest in
                let layout = try stage(.layout) { try OpenTypeLayout(metrics: current.metrics, projection: projection, requestGate: current.requestGate) }
                try requirePrepared(stage(.resources) { try current.prepare(.init(profile: selected, resources: current.closure)) })
                let result = try requireLayout(stage(.layout) { try layout.layout(layoutRequest) })
                try cancelled()
                return try nativeResult(result, fonts: current, request: request, profile: .katex0191, registry: registry.identity, producer: producer)
            }
        }, close: { try closeOwner(owner) })
    }

    private func sharedOpenTypeText(_ notation: ValidatedNotationDocument, profile: LayoutProfile, _ request: HeadlessRequest,
                                    _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let projection = try stage(.projection) { try SharedOpenTypeTextProjector().project(notation, profile: profile) }
        let mathFace = try requireMathFace(request.output)
        let math = try openTypeMathData(face: mathFace)
        var faces: [OpenTypeTextFace: Data] = [:]
        for face in mathFace.textFaces { faces[face] = try openTypeTextData(face, math: mathFace) }
        let owner = try stage(.resources) {
            try OpenTypeMathTextOwner(sharedMathData: math, textData: faces, nominalSize: DrawingPoints(request.pointSize),
                physicalRoleData: OpenTypeMathResources.accentRolesData(mathFace), decorationRoleData: OpenTypeMathResources.decorationRolesData(mathFace),
                sharedProfile: profile, face: mathFace)
        }
        return try withHeadlessResource({
            let token = RequestToken(id: request.documentID, generation: request.revision)
            return try owner.performShared(token: token, notation: notation, profile: profile) { current, _ in
                let prepared = try stage(.projection) { try current.prepareShared(projection) }
                let layout = try stage(.layout) { try OpenTypeSharedTextLayout(metrics: current.math.metrics, requestGate: current.math.requestGate) }
                let result = try stage(.layout) { try layout.layout(prepared, projection: projection) }
                try cancelled()
                return try nativeResult(result, fonts: current, request: request, profile: .katex0191, registry: registry.identity, producer: producer)
            }
        }, close: { try closeOwner(owner) })
    }

    private func openTypeMathData(face: OpenTypeMathFace) throws -> Data {
        try stage(.resources) {
            // Supplied resources replace STIX Two only; IBM Plex is always packaged.
            if face != .stixTwo { return try OpenTypeMathResources.mathData(face) }
            switch openTypeResources {
            case .packaged: return try OpenTypeMathResources.mathData(.stixTwo)
            case .supplied(let supplied):
                try OpenTypeMathResources.checkLayoutResources(.stixTwo)
                guard let data = supplied.math else { throw HeadlessFailure(.resources, "Missing supplied STIX math font") }
                return data
            }
        }
    }
    private func openTypeTextData(_ face: OpenTypeTextFace, math: OpenTypeMathFace) throws -> Data {
        try stage(.resources) {
            if math != .stixTwo { return try OpenTypeMathResources.textData(face) }
            switch openTypeResources {
            case .packaged: return try OpenTypeMathResources.stixTextData(face)
            case .supplied(let supplied):
                let role: HeadlessTextFace
                switch face { case .regular: role = .regular; case .italic: role = .italic
                case .bold: role = .bold; case .boldItalic: role = .boldItalic
                // Supplied resources replace the STIX faces only; Plex Sans and Mono stay packaged.
                default: return try OpenTypeMathResources.stixTextData(face) }
                guard let data = supplied.textFaces[role] else { throw HeadlessFailure(.resources, "Missing supplied STIX text face: \(role.rawValue)") }
                return data
            }
        }
    }
    private func kaTeXOwner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        let shared = try RegistrySnapshot.w24EverydayOwnerSelectionsShared()
        if shared.registry == registry.identity {
            return try KaTeXFontProvider(context: .w24EverydaySource, operatorSelection: shared.operatorDelimiter,
                tableSelection: shared.table, authoringSelection: shared.authoring, featureSelection: shared.feature)
        }
        return try KaTeXFontProvider(context: .w24EverydaySource, operatorSelection: registry.operatorDelimiterSelection(),
            tableSelection: registry.tableSelection(), authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }
    private func backend(_ output: HeadlessOutput) -> HeadlessBackend? {
        switch output { case .svg(let b), .pdf(let b), .png(let b, _): b; case .presentationMathML: nil }
    }
    /// The OpenType math face an output draws with, or nil for KaTeX fonts and MathML.
    private func mathFace(_ output: HeadlessOutput) -> OpenTypeMathFace? {
        switch backend(output) { case .openType: .stixTwo; case .ibmPlex: .ibmPlex; case .kaTeXFonts, nil: nil }
    }
    private func requireMathFace(_ output: HeadlessOutput) throws -> OpenTypeMathFace {
        guard let face = mathFace(output) else { throw HeadlessFailure(.request, "An OpenType backend was not selected") }
        return face
    }
    private func requirePrepared(_ value: ResourcePreparationOutcome) throws {
        switch value { case .prepared: return
        case .unavailable(let d), .unsupported(let d), .failed(let d): throw HeadlessFailure(.resources, "Font preparation failed", diagnostics: d) }
    }
    private func requireLayout(_ value: NativeOutcome) throws -> LayoutResult {
        switch value { case .laidOut(let v): v
        case .unavailable(let d), .unsupported(let d), .rejected(let d), .failed(let d): throw HeadlessFailure(.layout, "Layout did not complete", diagnostics: d)
        case .notImplemented: throw HeadlessFailure(.layout, "Layout is not implemented for this input") }
    }
    private func mathMLResult(_ outcome: CoreExportOutcome, profile: SourceProfile, registry: RegistryIdentity, producer: String, provenance: Bool) throws -> HeadlessResult {
        switch outcome {
        case .exported(let bundle):
            return HeadlessResult(data: Data((provenance ? bundle.markup : CoreExporter.slim(bundle.markup)).utf8), mediaType: "application/mathml+xml", stylesheet: bundle.css,
                sourceDocument: bundle.notation.draft.sources.primary, sourceProfile: profile, registry: registry, compilerProducer: producer,
                backend: nil, layoutProfile: nil, layoutProducer: nil, rendererRevision: nil,
                fontResources: bundle.resourceDependencies, metrics: nil, viewport: nil, mathMLTarget: bundle.coreSnapshot,
                mathMLProducer: bundle.stylesheetRevision, nativeLayout: nil, nativePDF: nil)
        case .unavailable(let d), .unsupported(let d), .failed(let d): throw HeadlessFailure(.mathML, "MathML export did not complete", diagnostics: d)
        }
    }
    private func nativeResult(_ layout: LayoutResult, fonts: any NativeFontAccess, request: HeadlessRequest,
                              profile: SourceProfile, registry: RegistryIdentity, producer: String) throws -> HeadlessResult {
        let list = layout.displayList
        let drawingFonts = testHooks?.wrapDrawingFonts?(fonts) ?? fonts
        let viewport = try stage(.drawing) { try FormulaViewport(metrics: list.metrics, padding: request.padding) }
        guard viewport.size.width > 0, viewport.size.height > 0 else { throw HeadlessFailure(.output, "Empty output frame; use positive padding") }
        guard viewport.size.width <= 65_536, viewport.size.height <= 65_536 else { throw HeadlessFailure(.output, "Output dimensions exceed the point-size limit") }
        let foreground = cgColor(request.foreground)
        let bytes: Data; let media: String; let pixels: (Int, Int)?; let pdf: QuartzPDFArtifact?
        switch request.output {
        case .svg:
            bytes = try stage(.drawing) {
                try SVGRenderer.render(list, viewport: .init(width: viewport.size.width, height: viewport.size.height,
                                                             baselineX: viewport.baseline.x, baselineY: viewport.baseline.y),
                                       foreground: svgColor(request.foreground), background: svgColor(request.background)) { resource, size, glyph in
                    try SVGFontOutlines.resolve(resource, size: size, glyph: glyph, fonts: drawingFonts)
                }
            }
            media = "image/svg+xml"; pixels = nil; pdf = nil
        case .pdf:
            let artifact = try stage(.drawing) { try QuartzRenderer.pdf(list, fonts: drawingFonts, padding: request.padding, foreground: foreground) }
            bytes = artifact.data; pdf = artifact
            media = "application/pdf"; pixels = nil
        case .png(_, let scale):
            let pixelWidth = ceil(viewport.size.width * scale), pixelHeight = ceil(viewport.size.height * scale)
            guard pixelWidth.isFinite, pixelHeight.isFinite, pixelWidth >= 1, pixelHeight >= 1,
                  pixelWidth <= 16_384, pixelHeight <= 16_384,
                  pixelWidth * pixelHeight <= Double(request.maxPixels) else {
                throw HeadlessFailure(.output, "PNG dimensions exceed the requested or hard pixel bound")
            }
            let w = Int(pixelWidth), h = Int(pixelHeight)
            bytes = try stage(.drawing) {
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    throw HeadlessFailure(.drawing, "Unable to create bounded PNG bitmap")
                }
                context.setFillColor(cgColor(request.background)); context.fill(CGRect(x: 0, y: 0, width: w, height: h))
                context.scaleBy(x: scale, y: scale)
                _ = try QuartzRenderer.draw(list, in: context, fonts: drawingFonts, viewport: viewport, coordinates: .bottomLeftYUp, foreground: foreground)
                guard let image = context.makeImage() else { throw HeadlessFailure(.drawing, "Unable to create bitmap image") }
                let output = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
                    throw HeadlessFailure(.output, "Unable to create PNG encoder")
                }
                CGImageDestinationAddImage(destination, image, nil)
                guard CGImageDestinationFinalize(destination) else { throw HeadlessFailure(.output, "PNG encoding failed") }
                return output as Data
            }
            media = "image/png"; pixels = (w, h); pdf = nil
        case .presentationMathML: throw HeadlessFailure(.output, "MathML has no native drawing stage")
        }
        testHooks?.beforePublication?()
        try cancelled()
        let frame = HeadlessViewport(width: viewport.size.width, height: viewport.size.height,
            baselineX: viewport.baseline.x, baselineY: viewport.baseline.y, pixelWidth: pixels?.0, pixelHeight: pixels?.1)
        return HeadlessResult(data: bytes, mediaType: media, stylesheet: nil, sourceDocument: layout.request.notation.draft.sources.primary, sourceProfile: profile, registry: registry,
            compilerProducer: producer, backend: backend(request.output), layoutProfile: list.profile, layoutProducer: list.producer,
            rendererRevision: QuartzRenderer.revision, fontResources: list.resources.fonts,
            metrics: list.metrics, viewport: frame, mathMLTarget: nil, mathMLProducer: nil,
            nativeLayout: layout, nativePDF: pdf)
    }
    private func svgColor(_ c: HeadlessColor) -> SVGRenderer.Color { .init(red: c.red, green: c.green, blue: c.blue, alpha: c.alpha) }
    private func cgColor(_ c: HeadlessColor) -> CGColor { CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha) }
    private func closeOwner(_ owner: any NativeFontAccess) throws {
        do { try owner.close(); testHooks?.ownerClosed?(true) }
        catch { testHooks?.ownerClosed?(false); throw error }
    }
    private func cancelled() throws { if withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) { throw HeadlessFailure(.cancelled, "Request cancelled") } }
    private func stage<T>(_ stage: HeadlessStage, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let failure as HeadlessFailure { throw failure }
        catch { throw HeadlessFailure(stage, String(describing: error)) }
    }
}
#endif
