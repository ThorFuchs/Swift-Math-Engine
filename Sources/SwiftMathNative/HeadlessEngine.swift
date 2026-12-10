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

/// Synchronous per-call composition. Native resource owners stay on the calling thread.
public struct HeadlessEngine: Sendable {
    public let openTypeResources: HeadlessOpenTypeResources
    private let testHooks: HeadlessTestHooks?
    public init(openTypeResources: HeadlessOpenTypeResources = .packaged) {
        self.openTypeResources = openTypeResources
        self.testHooks = nil
    }
    init(openTypeResources: HeadlessOpenTypeResources = .packaged, testHooks: HeadlessTestHooks) {
        self.openTypeResources = openTypeResources
        self.testHooks = testHooks
    }

    public func render(_ request: HeadlessRequest) throws -> HeadlessResult {
        if request.input == .latest { return try renderLatest(request) }
        return try renderImpl(request)
    }

    /// The single public profile: the one grammar. On OpenType the established
    /// layout is tried first, then the structural and the brace-label layouts;
    /// a layout that fails while projecting, laying out or exporting MathML
    /// hands over to the next. Source, request, resource, drawing, output and
    /// cancellation failures are final.
    private func renderLatest(_ request: HeadlessRequest) throws -> HeadlessResult {
        let fallible: Set<HeadlessStage> = [.source, .projection, .layout, .mathML]
        var sourceDiagnostics: [Diagnostic] = []
        var later: HeadlessFailure?
        let order = HeadlessInput.latestOrder(request.mode, backend: backend(request.output))
        let reported: Set<HeadlessInput> = [.math]
        for input in order {
            // Ordinary math on OpenType tries the established W24 layout first, then the
            // structural W26 contract (generalized fractions, tables, decorations), then
            // the brace-label layout. A source rejection is final for all three.
            let selections: [HeadlessOpenTypeMathSelection] = input == .math && mathFace(request.output) != nil
                ? [.established, .structural, .braceLabels, .shared] : [.established]
            selection: for selection in selections {
                do {
                    return try render(request.selecting(input, openTypeMathSelection: selection))
                } catch let failure as HeadlessFailure where fallible.contains(failure.stage) {
                    if failure.stage == .source {
                        if reported.contains(input) { sourceDiagnostics += failure.diagnostics }
                        break selection
                    } else if later == nil {
                        later = failure
                    }
                }
            }
        }
        // A route that accepted the source failed later: that is the more useful report.
        if let later { throw later }
        throw HeadlessFailure(.source, "Source compilation failed", diagnostics: sourceDiagnostics)
    }

    private func renderImpl(_ request: HeadlessRequest) throws -> HeadlessResult {
        try cancelled()
        guard !request.documentID.isEmpty, request.documentID.utf8.count <= 1024,
              request.pointSize.isFinite, (1...512).contains(request.pointSize),
              request.padding.isFinite, (0...1024).contains(request.padding),
              request.foreground.isValid, request.background.isValid,
              (1...67_108_864).contains(request.maxPixels) else {
            throw HeadlessFailure(.request, "Invalid document identity, size, color, padding or pixel limit")
        }
        if request.openTypeMathSelection != .established && (request.input != .math || mathFace(request.output) == nil) {
            throw HeadlessFailure(.request, "The structural OpenType selection requires ordinary math and an OpenType output")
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
                               mode: request.mode == .inline ? .inline : .display, budgets: request.budgets)
        }
        let compiler = TeXCompiler(registry: registry)
        try cancelled()
        switch request.input {
        case .latest:
            throw HeadlessFailure(.request, "The latest profile is resolved before route execution")
        case .math:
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
                let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
                let outcome = try stage(.mathML) { try MathEngine(exporter: exporter).export(document, target: .presentationW23) }
                testHooks?.beforePublication?()
                try cancelled()
                return try mathMLResult(outcome, profile: profile, registry: registry.identity, producer: compiler.producerRevision)
            }
            switch backend(request.output) {
            case .kaTeXFonts: return try mathKaTeX(document, request, registry, compiler.producerRevision)
            case .openType, .ibmPlex: return try mathOpenType(document, request, registry, compiler.producerRevision)
            case nil: throw HeadlessFailure(.request, "Native backend was not selected")
            }
        }
    }

    /// Render completely first; Foundation's atomic write does not publish partial data.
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
        if document.draft.nodes.contains(where: { $0.textIntent != nil }) {
            // Text in the one grammar uses the prepared KaTeX text faces.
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
        return try withHeadlessResource({
        let engine = MathEngine(preparer: owner, layouter: KaTeXLayout(metrics: owner.metrics))
        let prepared = try stage(.resources) { try engine.prepare(.init(profile: .rhoeTeXW24, resources: owner.closure)) }
        try requirePrepared(prepared)
        let layoutRequest = try stage(.layout) { try LayoutRequest(notation: document, profile: .rhoeTeXW24,
            nominalSize: DrawingPoints(request.pointSize), resources: owner.closure) }
        let result = try requireLayout(stage(.layout) { try engine.layout(layoutRequest) })
        try cancelled()
        let output = try nativeResult(result, fonts: owner, request: request, profile: .katex0191, registry: registry.identity, producer: producer)
        return output
        }, close: { try closeOwner(owner) })
    }

    private func mathOpenType(_ document: ValidatedNotationDocument, _ request: HeadlessRequest,
                              _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        if document.draft.nodes.contains(where: { $0.textIntent != nil }) {
            // Text in the one grammar uses the shared math and text faces.
            return try sharedOpenTypeText(document, profile: .openTypeSharedText, request, registry, producer)
        }
        if request.openTypeMathSelection == .shared { return try sharedOpenTypeMath(document, request, registry, producer) }
        let structural = request.openTypeMathSelection != .established
        let selected: LayoutProfile = request.openTypeMathSelection == .braceLabels ? .openTypeRC1BraceLabelsV1
            : structural ? .openTypeW25V5 : .openTypeW24
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().project(document, profile: selected) }
        let face = try requireMathFace(request.output)
        let data = try openTypeMathData(structural: structural, face: face)
        let owner = try stage(.resources) {
            let identity: OpenTypeMathResourceIdentity = try structural ? .w26Dotless(face) : .w24(face)
            let accentRoles = try structural ? OpenTypeMathResources.accentRolesData(face) : nil
            let decorationRoles = try structural ? OpenTypeMathResources.decorationRolesData(face) : nil
            return try OpenTypeFontProvider(data: data, identity: identity, profile: selected,
                physicalRoleData: accentRoles, decorationRoleData: decorationRoles)
        }
        return try withHeadlessResource({
                let layoutRequest = try stage(.layout) { try LayoutRequest(notation: document, profile: selected,
                    nominalSize: DrawingPoints(request.pointSize), resources: owner.closure) }
                return try owner.perform(token: .init(id: request.documentID, generation: request.revision), request: layoutRequest) { current in
                    let layout = try stage(.layout) { try OpenTypeLayout(metrics: current.metrics, projection: projection, requestGate: current.requestGate) }
                    try requirePrepared(stage(.resources) { try current.prepare(.init(profile: selected, resources: current.closure)) })
                    let result = try requireLayout(stage(.layout) { try layout.layoutWithSelections(layoutRequest).outcome })
                    try cancelled()
                    return try nativeResult(result, fonts: current, request: request, profile: .katex0191, registry: registry.identity, producer: producer)
                }
        }, close: { try closeOwner(owner) })
    }

    /// The shared math layout over the one grammar's notation.
    private func sharedOpenTypeMath(_ document: ValidatedNotationDocument, _ request: HeadlessRequest,
                                    _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let selected: LayoutProfile = .openTypeSharedText
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().project(document, profile: selected) }
        let face = try requireMathFace(request.output)
        let data = try openTypeMathData(structural: true, face: face)
        let owner = try stage(.resources) {
            let identity: OpenTypeMathResourceIdentity = try .w26Dotless(face)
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
        let math = try openTypeMathData(structural: true, face: mathFace)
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

    private func openTypeMathData(structural: Bool = false, face: OpenTypeMathFace) throws -> Data {
        try stage(.resources) {
            // Supplied resources replace STIX Two only; IBM Plex is always packaged.
            if face != .stixTwo { return try OpenTypeMathResources.mathData(face, structural ? .dotless : .w24) }
            switch openTypeResources {
            case .packaged: return try structural ? OpenTypeMathResources.stixW26DotlessData() : OpenTypeMathResources.stixW24Data()
            case .supplied(let supplied):
                if structural {
                    _ = try OpenTypeMathResources.manifestData()
                    _ = try OpenTypeMathResources.w25ManifestData()
                    _ = try OpenTypeMathResources.w25LogicalMapData()
                    _ = try OpenTypeMathResources.w26AccentManifestData()
                    _ = try OpenTypeMathResources.w26DecorationManifestData()
                    _ = try OpenTypeMathResources.w26DotlessManifestData()
                    _ = try OpenTypeMathResources.w26DotlessLogicalMapData()
                } else {
                    _ = try OpenTypeMathResources.w24ManifestData()
                    _ = try OpenTypeMathResources.w24LogicalMapData()
                }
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
    private func mathMLResult(_ outcome: CoreExportOutcome, profile: SourceProfile, registry: RegistryIdentity, producer: String) throws -> HeadlessResult {
        switch outcome {
        case .exported(let bundle):
            return HeadlessResult(data: Data(bundle.markup.utf8), mediaType: "application/mathml+xml", stylesheet: bundle.css,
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
