import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import RhoeMath
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathTeX
import RhoeMathNotation
import RhoeMathMathML
import RhoeMathFontData
import RhoeMathAppleFonts
import RhoeMathLayout
import RhoeMathQuartz
import RhoeMathOpenTypeResources
import RhoeMathNativeContracts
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
                throw HeadlessFailure(failure.stage, "\(failure.message); \(detail)", diagnostics: failure.diagnostics, code: failure.code)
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
        if request.input == .sharedV1 || request.input == .sharedV2 || request.input == .sharedV3 || request.input == .sharedV4 || (request.input == .sharedV5 || (request.input == .sharedV6 || (request.input == .sharedV7 || (request.input == .sharedV8 || (request.input == .sharedV9 || (request.input == .sharedV10 || (request.input == .sharedV11 || (request.input == .sharedV12 || (request.input == .sharedV13 || (request.input == .sharedV14 || request.input == .sharedV15)))))))))) { return try executeShared(request).result }
        return try renderImpl(request)
    }

    /// Execute the selected shared frontend and output exactly once, retaining
    /// the actual authenticated compilation for another package consumer.
    public func executeShared(_ request: HeadlessRequest) throws -> SharedEngineExecution {
        guard request.input == .sharedV1 || request.input == .sharedV2 || request.input == .sharedV3 || request.input == .sharedV4 || (request.input == .sharedV5 || (request.input == .sharedV6 || (request.input == .sharedV7 || (request.input == .sharedV8 || (request.input == .sharedV9 || (request.input == .sharedV10 || (request.input == .sharedV11 || (request.input == .sharedV12 || (request.input == .sharedV13 || (request.input == .sharedV14 || request.input == .sharedV15)))))))))) else {
            throw HeadlessFailure(.request, "Shared execution requires the explicit shared source selection")
        }
        var actual: AuthenticatedMacroCompilation?
        let result = try renderImpl(request) { actual = $0 }
        guard let actual else { throw HeadlessFailure(.source, "Shared compiler did not produce its live result") }
        return SharedEngineExecution(compilation: actual, result: result)
    }

    /// Export from the very same live compilation, without a second parse or
    /// activating a decoded inspection as source authority.
    public func exportSharedPresentation(_ execution: SharedEngineExecution) throws -> HeadlessResult {
        try cancelled()
        let compilation = execution.compilation
        guard compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV2 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || (compilation.request.selection == .sharedV5 || (compilation.request.selection == .sharedV6 || (compilation.request.selection == .sharedV7 || (compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15)))))))))) else {
            throw HeadlessFailure(.source, "Presentation requires the shared live compilation")
        }
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySource() }
        guard compilation.request.compile.registry == registry.identity,
              execution.result.sourceDocument == compilation.request.compile.sources.primary else {
            throw HeadlessFailure(.source, "Presentation source differs from the shared execution")
        }
        let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
        let outcome = try stage(.mathML) { try exporter.exportMacro(compilation) }
        try cancelled()
        return try mathMLResult(outcome, profile: .katex0191, registry: registry.identity,
                                producer: compilation.request.selection.compilerProducer)
    }

    private func renderImpl(_ request: HeadlessRequest,
                            onSharedCompilation: ((AuthenticatedMacroCompilation) -> Void)? = nil) throws -> HeadlessResult {
        try cancelled()
        guard !request.documentID.isEmpty, request.documentID.utf8.count <= 1024,
              request.pointSize.isFinite, (1...512).contains(request.pointSize),
              request.padding.isFinite, (0...1024).contains(request.padding),
              request.foreground.isValid, request.background.isValid,
              (1...67_108_864).contains(request.maxPixels) else {
            throw HeadlessFailure(.request, "Invalid document identity, size, color, padding or pixel limit")
        }
        if let width = request.equationWidth {
            guard width.isFinite, width > 0, width <= 65_536,
                  request.input == .sharedV15, request.mode == .display, backend(request.output) != nil else {
                throw HeadlessFailure(.request, "Equation width requires a current display layout", code: .unsupportedFeature)
            }
        }
        if request.input != .math && request.input != .macroStructuresV2 && request.input != .macroDefinitionsV1 && request.input != .macroDefinitionsV2 && request.input != .macroBuiltinsV1 && request.input != .sharedV1 && request.input != .sharedV2 && request.input != .sharedV3 && request.input != .sharedV4 && request.input != .sharedV5 && request.input != .sharedV6 && request.input != .sharedV7 && request.input != .sharedV8 && (request.input != .sharedV9 && (request.input != .sharedV10 && (request.input != .sharedV11 && (request.input != .sharedV12 && (request.input != .sharedV13 && (request.input != .sharedV14 && request.input != .sharedV15)))))) && request.mode != .inline {
            throw HeadlessFailure(.request, "The selected mixed-text profile is inline only")
        }
        if request.openTypeMathSelection != .established && (request.input != .math || backend(request.output) != .openType) {
            throw HeadlessFailure(.request, "The structural OpenType selection requires ordinary math and an OpenType output")
        }
        if case .pdf = request.output, request.background.alpha != 0 {
            throw HeadlessFailure(.request, "PDF background color is not supported by this selection")
        }
        if case .png(_, let scale) = request.output, !scale.isFinite || scale <= 0 || scale > 8 {
            throw HeadlessFailure(.request, "PNG pixels-per-point must be finite and in (0, 8]")
        }
        try stage(.request) { try request.budgets.validate() }
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySource() }
        let profile: SourceProfile = switch request.input {
        case .math, .macroStructuresV2, .macroDefinitionsV1, .macroDefinitionsV2, .macroBuiltinsV1, .sharedV1, .sharedV2, .sharedV3, .sharedV4, .sharedV5, .sharedV6, .sharedV7, .sharedV8, .sharedV9, .sharedV10, .sharedV11, .sharedV12, .sharedV13, .sharedV15, .sharedV14: .katex0191
        case .mixedText: .katex0191TextV3
        case .mixedTextUnicode, .mixedTextUnicodeComposition: .katex0191TextV4
        }
        let source = SourceDocument(key: .init(documentID: request.documentID, revision: request.revision),
                                    text: request.source, profile: profile)
        let compileRequest = try stage(.source) {
            try CompileRequest(sources: .init(primary: source), registry: registry.identity,
                               mode: request.mode == .inline ? .inline : .display, budgets: request.budgets)
        }
        let compiler = TeXCompiler(registry: registry)
        try cancelled()
        switch request.input {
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
            case .openType: return try mathOpenType(document, request, registry, compiler.producerRevision)
            case nil: throw HeadlessFailure(.request, "Native backend was not selected")
            }
        case .macroStructuresV2, .macroDefinitionsV1, .macroDefinitionsV2, .macroBuiltinsV1, .sharedV1, .sharedV2, .sharedV3, .sharedV4, .sharedV5, .sharedV6, .sharedV7, .sharedV8, .sharedV9, .sharedV10, .sharedV11, .sharedV12, .sharedV13, .sharedV15, .sharedV14:
            let selection: MacroSelection = request.input == .sharedV15 ? .sharedV15 : (request.input == .sharedV14 || request.input == .sharedV15) ? .sharedV14 : request.input == .sharedV13 ? .sharedV13 : request.input == .sharedV12 ? .sharedV12 : request.input == .sharedV11 ? .sharedV11 : request.input == .sharedV10 ? .sharedV10 : request.input == .sharedV9 ? .sharedV9 : request.input == .sharedV8 ? .sharedV8 : request.input == .sharedV7 ? .sharedV7 : request.input == .sharedV6 ? .sharedV6 : request.input == .sharedV5 ? .sharedV5 : request.input == .sharedV4 ? .sharedV4 : request.input == .sharedV3 ? .sharedV3 : request.input == .sharedV2 ? .sharedV2 : request.input == .sharedV1 ? .sharedV1 : request.input == .macroBuiltinsV1 ? .builtinsV1 : request.input == .macroDefinitionsV2 ? .definitionsV2 : request.input == .macroDefinitionsV1 ? .definitionsV1 : .structuresV2
            let selected = try stage(.source) { try MacroCompileRequest(compile: compileRequest, selection: selection) }
            let outcome = try stage(.source) { try compiler.compileMacro(selected) }
            let compilation: AuthenticatedMacroCompilation
            switch outcome {
            case .compiled(let value): compilation = value
            case .rejected(let diagnostics): throw HeadlessFailure(.source, "Macro source compilation failed", diagnostics: diagnostics)
            }
            if request.input == .sharedV1 || request.input == .sharedV2 || request.input == .sharedV3 || request.input == .sharedV4 || (request.input == .sharedV5 || (request.input == .sharedV6 || (request.input == .sharedV7 || (request.input == .sharedV8 || (request.input == .sharedV9 || (request.input == .sharedV10 || (request.input == .sharedV11 || (request.input == .sharedV12 || (request.input == .sharedV13 || (request.input == .sharedV14 || request.input == .sharedV15)))))))))) { onSharedCompilation?(compilation) }
            try cancelled()
            let producer = selected.selection.compilerProducer
            if case .presentationMathML = request.output {
                let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
                let exported = try stage(.mathML) { try exporter.exportMacro(compilation) }
                testHooks?.beforePublication?()
                try cancelled()
                return try mathMLResult(exported, profile: profile, registry: registry.identity, producer: producer)
            }
            switch backend(request.output) {
            case .kaTeXFonts: return try macroKaTeX(compilation, request, registry, producer)
            case .openType: return try macroOpenType(compilation, request, registry, producer)
            case nil: throw HeadlessFailure(.request, "Native backend was not selected")
            }
        case .mixedText, .mixedTextUnicode, .mixedTextUnicodeComposition:
            let selection: TextSelection = request.input == .mixedText ? .inlineTextV3 : .inlineTextV4
            let textRequest = try stage(.source) { try TextCompileRequest(compile: compileRequest, selection: selection) }
            let availability = try stage(.source) { try MathEngine(textCompiler: compiler).compileText(textRequest) }
            let compilation: AuthenticatedTextCompilation
            switch availability {
            case .completed(.compiled(let value)): compilation = value
            case .completed(.rejected(let diagnostics)), .unavailable(let diagnostics):
                throw HeadlessFailure(.source, "Text compilation failed", diagnostics: diagnostics)
            }
            try cancelled()
            let producer = selection.compilerProducer
            if case .presentationMathML = request.output {
                let exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: .textStylesV2)
                let outcome = try stage(.mathML) { try MathEngine(textExporter: exporter).exportText(compilation) }
                testHooks?.beforePublication?()
                try cancelled()
                return try mathMLResult(outcome, profile: profile, registry: registry.identity, producer: producer)
            }
            switch backend(request.output) {
            case .kaTeXFonts:
                guard selection == .inlineTextV3 else {
                    throw HeadlessFailure(.layout, "The explicit V4 Unicode text selection has no KaTeX-font layout")
                }
                return try textKaTeX(compilation, request, registry, producer)
            case .openType: return try textOpenType(compilation, request, registry, producer)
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
        let structural = request.openTypeMathSelection != .established
        let selected: LayoutProfile = request.openTypeMathSelection == .braceLabels ? .openTypeRC1BraceLabelsV1
            : structural ? .openTypeW25V5 : .openTypeW24
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().project(document, profile: selected) }
        let data = try openTypeMathData(structural: structural)
        let owner = try stage(.resources) {
            let identity: OpenTypeMathResourceIdentity = try structural ? OpenTypeW26DotlessContract.resources : .stixW24()
            let accentRoles = try structural ? OpenTypeMathResources.w26AccentRolesData() : nil
            let decorationRoles = try structural ? OpenTypeMathResources.w26DecorationRolesData() : nil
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

    private func macroKaTeX(_ compilation: AuthenticatedMacroCompilation, _ request: HeadlessRequest,
                            _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        try macroKaTeXMany(compilation, request, registry, producer, outputs: [request.output])[0]
    }
    private func macroOpenType(_ compilation: AuthenticatedMacroCompilation, _ request: HeadlessRequest,
                               _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        try macroOpenTypeMany(compilation, request, registry, producer, outputs: [request.output])[0]
    }
    private func replacingOutput(_ request: HeadlessRequest, _ output: HeadlessOutput) -> HeadlessRequest {
        .init(source: request.source, documentID: request.documentID, revision: request.revision,
              input: request.input, mode: request.mode, output: output, pointSize: request.pointSize,
              padding: request.padding, foreground: request.foreground, background: request.background,
              maxPixels: request.maxPixels, budgets: request.budgets, openTypeMathSelection: request.openTypeMathSelection,
              equationWidth: request.equationWidth)
    }

    /// Layout once and draw each requested output while the same native owner is live.
    package func renderSharedCompilation(_ compilation: AuthenticatedMacroCompilation, request: HeadlessRequest,
                                         outputs: [HeadlessOutput]) throws -> [HeadlessResult] {
        try cancelled()
        guard compilation.request.selection == .sharedV15, request.input == .sharedV15,
              request.source.utf8.elementsEqual(compilation.request.compile.sources.primary.text.utf8),
              request.documentID == compilation.request.compile.sources.primary.key.documentID,
              request.revision == compilation.request.compile.sources.primary.key.revision,
              (request.mode == .inline) == (compilation.request.compile.mode == .inline),
              !outputs.isEmpty, outputs.count <= 8,
              let selected = backend(outputs[0]), outputs.allSatisfy({ backend($0) == selected }),
              !request.documentID.isEmpty, request.documentID.utf8.count <= 1024,
              request.pointSize.isFinite, (1...512).contains(request.pointSize),
              request.padding.isFinite, (0...1024).contains(request.padding),
              request.foreground.isValid, request.background.isValid,
              (1...67_108_864).contains(request.maxPixels) else {
            throw HeadlessFailure(.request, "Invalid shared layout request")
        }
        if let width = request.equationWidth {
            guard width.isFinite, width > 0, width <= 65_536, request.mode == .display else {
                throw HeadlessFailure(.request, "Equation width requires a current display layout", code: .unsupportedFeature)
            }
        }
        let registry = try stage(.resources) { try RegistrySnapshot.w24EverydaySource() }
        guard registry.identity == compilation.request.compile.registry else {
            throw HeadlessFailure(.resources, "Compilation registry does not match the layout registry")
        }
        let producer = compilation.request.selection.compilerProducer
        switch selected {
        case .kaTeXFonts: return try macroKaTeXMany(compilation, request, registry, producer, outputs: outputs)
        case .openType: return try macroOpenTypeMany(compilation, request, registry, producer, outputs: outputs)
        }
    }

    private func macroKaTeXMany(_ compilation: AuthenticatedMacroCompilation, _ request: HeadlessRequest,
                            _ registry: RegistrySnapshot, _ producer: String, outputs: [HeadlessOutput]) throws -> [HeadlessResult] {
        let owner = try stage(.resources) { try kaTeXOwner(registry) }
        return try withHeadlessResource({
            try requirePrepared(stage(.resources) { try owner.prepare(.init(profile: .rhoeTeXW24, resources: owner.closure)) })
            let sharedSpaces = try (compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV2 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || (compilation.request.selection == .sharedV5 || (compilation.request.selection == .sharedV6 || (compilation.request.selection == .sharedV7 || (compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15)))))))))))
                ? stage(.resources) { try compilation.request.selection == .sharedV15 ? owner.prepareSharedV15TextSpaces() : (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || compilation.request.selection == .sharedV14)) ? owner.prepareSharedV12TextSpaces() : compilation.request.selection == .sharedV11 ? owner.prepareSharedV11TextSpaces() : compilation.request.selection == .sharedV10 ? owner.prepareSharedV10TextSpaces() : compilation.request.selection == .sharedV9 ? owner.prepareSharedV9TextSpaces() : compilation.request.selection == .sharedV8 ? owner.prepareSharedV8TextSpaces() : owner.prepareUnicodeTextSpaces() } : nil
            let layout = try requireLayout(stage(.layout) {
                let layouter = KaTeXLayout(metrics: owner.metrics)
                if let sharedSpaces {
                    return try layouter.layoutSharedMacro(compilation, spaces: sharedSpaces, nominalSize: DrawingPoints(request.pointSize),
                                                          equationWidth: request.equationWidth.map { try DrawingPoints($0) })
                }
                return try layouter.layoutMacro(compilation, nominalSize: DrawingPoints(request.pointSize), resources: owner.closure)
            })
            try cancelled()
            return try outputs.map { try nativeResult(layout, fonts: owner, request: replacingOutput(request, $0), profile: .katex0191, registry: registry.identity, producer: producer) }
        }, close: { try closeOwner(owner) })
    }

    private func macroOpenTypeMany(_ compilation: AuthenticatedMacroCompilation, _ request: HeadlessRequest,
                               _ registry: RegistrySnapshot, _ producer: String, outputs: [HeadlessOutput]) throws -> [HeadlessResult] {
        let custom: CustomOpenTypeMathFont?
        if case .supplied(let supplied) = openTypeResources, let bytes = supplied.math,
           bytes != (try OpenTypeMathResources.stixW26DotlessData()) {
            custom = try stage(.resources) { try CustomOpenTypeMathFont(bytes: bytes) }
        } else { custom = nil }
        if custom != nil && compilation.inspection.draft.nodes.contains(where: { $0.fontRecipe.map(StyledDigitContract.admits) == true }) {
            throw HeadlessFailure(.resources, "This styled-digit face is not yet supported with a custom math font", code: .unsupportedFeature)
        }
        if (compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || (compilation.request.selection == .sharedV5 || (compilation.request.selection == .sharedV6 || (compilation.request.selection == .sharedV7 || (compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15))))))))))), compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil || $0.fontRecipe.map(StyledDigitContract.admits) == true }) {
            return try sharedOpenTypeTextMany(compilation, request, registry, producer, outputs: outputs, custom: custom)
        }
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().projectMacro(compilation) }
        let shared = compilation.request.selection == .sharedV1 || compilation.request.selection == .sharedV2 || compilation.request.selection == .sharedV3 || compilation.request.selection == .sharedV4 || (compilation.request.selection == .sharedV5 || (compilation.request.selection == .sharedV6 || (compilation.request.selection == .sharedV7 || (compilation.request.selection == .sharedV8 || (compilation.request.selection == .sharedV9 || (compilation.request.selection == .sharedV10 || (compilation.request.selection == .sharedV11 || (compilation.request.selection == .sharedV12 || (compilation.request.selection == .sharedV13 || (compilation.request.selection == .sharedV14 || compilation.request.selection == .sharedV15))))))))))
        if compilation.request.selection == .sharedV2, compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil }) {
            throw HeadlessFailure(.projection, "Shared v2 mixed-text OpenType is not yet connected")
        }
        let data = try openTypeMathData(structural: shared)
        let selected = compilation.request.selection.openTypeProfile
        let owner = try stage(.resources) {
            let identity: OpenTypeMathResourceIdentity = try custom?.identity ?? (shared ? OpenTypeW26DotlessContract.resources : .stixW24())
            let accents = try shared && custom == nil ? OpenTypeMathResources.w26AccentRolesData() : nil
            let decorations = try shared && custom == nil ? OpenTypeMathResources.w26DecorationRolesData() : nil
            return try OpenTypeFontProvider(data: data, identity: identity, profile: selected,
                                            physicalRoleData: accents, decorationRoleData: decorations)
        }
        return try withHeadlessResource({
            try owner.performMacro(token: .init(id: request.documentID, generation: request.revision), compilation: compilation,
                                   nominalSize: DrawingPoints(request.pointSize), equationWidth: request.equationWidth.map { try DrawingPoints($0) }) { current, layoutRequest in
                let layout = try stage(.layout) { try OpenTypeLayout(metrics: current.metrics, projection: projection, requestGate: current.requestGate) }
                try requirePrepared(stage(.resources) { try current.prepare(.init(profile: selected, resources: current.closure)) })
                let result = try requireLayout(stage(.layout) { try layout.layout(layoutRequest) })
                try cancelled()
                return try outputs.map { try nativeResult(result, fonts: current, request: replacingOutput(request, $0), profile: .katex0191, registry: registry.identity, producer: producer) }
            }
        }, close: { try closeOwner(owner) })
    }

    private func sharedOpenTypeTextMany(_ compilation: AuthenticatedMacroCompilation, _ request: HeadlessRequest,
                                    _ registry: RegistrySnapshot, _ producer: String, outputs: [HeadlessOutput], custom: CustomOpenTypeMathFont? = nil) throws -> [HeadlessResult] {
        let projection = try stage(.projection) { try SharedOpenTypeTextProjector().project(compilation) }
        let math = try openTypeMathData(structural: true)
        var faces: [OpenTypeTextFace: Data] = [:]
        let wantedFaces = custom != nil ? OpenTypeTextFace.stixFaces : (compilation.request.selection == .sharedV15 ? OpenTypeTextFace.sharedFaces : OpenTypeTextFace.stixFaces)
        for face in wantedFaces { faces[face] = try openTypeTextData(face) }
        let owner = try stage(.resources) {
            if let custom {
                return try OpenTypeMathTextOwner(customMathData: math, identity: custom.identity, textData: faces, nominalSize: DrawingPoints(request.pointSize))
            }
            let needsDigits = compilation.inspection.draft.nodes.contains { $0.fontRecipe.map(StyledDigitContract.admits) == true }
            let digitFonts = try needsDigits ? kaTeXOwner(registry) : nil
            do {
                return try OpenTypeMathTextOwner(sharedMathData: math, textData: faces, nominalSize: DrawingPoints(request.pointSize),
                    physicalRoleData: OpenTypeMathResources.w26AccentRolesData(), decorationRoleData: OpenTypeMathResources.w26DecorationRolesData(),
                    sharedProfile: compilation.request.selection.openTypeProfile, digitFonts: digitFonts)
            } catch { try? digitFonts?.close(); throw error }
        }
        return try withHeadlessResource({
            let token = RequestToken(id: request.documentID, generation: request.revision)
            return try owner.performShared(token: token, compilation: compilation, equationWidth: request.equationWidth.map { try DrawingPoints($0) }) { current, _ in
                let prepared = try stage(.projection) { try current.prepareShared(projection) }
                let layout = try stage(.layout) { try OpenTypeSharedTextLayout(metrics: current.math.metrics, requestGate: current.math.requestGate) }
                let result = try stage(.layout) { try layout.layout(prepared, projection: projection) }
                try cancelled()
                return try outputs.map { try nativeResult(result, fonts: current, request: replacingOutput(request, $0), profile: .katex0191, registry: registry.identity, producer: producer) }
            }
        }, close: { try closeOwner(owner) })
    }

    private func textKaTeX(_ compilation: AuthenticatedTextCompilation, _ request: HeadlessRequest,
                           _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let owner = try stage(.resources) { try kaTeXOwner(registry) }
        return try withHeadlessResource({
        let spaces = try stage(.resources) { try owner.prepareUnicodeTextSpaces() }
        let engine = MathEngine(textKaTeXAccentLayouter: KaTeXLayout(metrics: owner.metrics))
        let layoutRequest = try stage(.layout) { try TextKaTeXStyledRequest(compilation: compilation, spaces: spaces, nominalSize: DrawingPoints(request.pointSize)) }
        let result = try requireLayout(stage(.layout) { try engine.layoutAccentTextKaTeX(layoutRequest) })
        try cancelled()
        let output = try nativeResult(result, fonts: owner, request: request, profile: .katex0191TextV3, registry: registry.identity, producer: producer)
        return output
        }, close: { try closeOwner(owner) })
    }

    private func textOpenType(_ compilation: AuthenticatedTextCompilation, _ request: HeadlessRequest,
                              _ registry: RegistrySnapshot, _ producer: String) throws -> HeadlessResult {
        let expanded = compilation.request.selection == .inlineTextV4
        let expandedComposition = request.input == .mixedTextUnicodeComposition
        let projection = try stage(.projection) {
            try expandedComposition ? TextOpenTypeStyledProjector().projectExpandedWithRuledFractions(compilation)
                : expanded ? TextOpenTypeStyledProjector().projectExpanded(compilation)
                : TextOpenTypeStyledProjector().projectAccentsWithRuledFractions(compilation)
        }
        let math = try openTypeMathData()
        var faces: [OpenTypeTextFace: Data] = [:]
        for face in OpenTypeTextFace.stixFaces { faces[face] = try openTypeTextData(face) }
        let owner = try stage(.resources) { try OpenTypeMathTextOwner(mathData: math, textData: faces, nominalSize: DrawingPoints(request.pointSize)) }
        return try withHeadlessResource({
        let result = try stage(.layout) {
            func layout(_ current: OpenTypeMathTextOwner) throws -> HeadlessResult {
                let prepared = try stage(.projection) {
                    try expandedComposition ? current.prepareExpandedWithRuledFractions(projection)
                        : expanded ? current.prepareExpanded(projection) : current.prepareMixedWithRuledFractions(projection)
                }
                let layout = try OpenTypeMixedTextLayout(metrics: current.math.metrics, requestGate: current.math.requestGate)
                let output = try layout.layout(prepared, projection: projection)
                try cancelled()
                return try nativeResult(output, fonts: current, request: request, profile: compilation.request.selection.sourceProfile, registry: registry.identity, producer: producer)
            }
            let token = RequestToken(id: request.documentID, generation: request.revision)
            return try expanded ? owner.performExpanded(token: token, compilation: compilation) { current, _ in try layout(current) }
                : owner.performAccent(token: token, compilation: compilation) { current, _ in try layout(current) }
        }
        return result
        }, close: { try closeOwner(owner) })
    }

    private func openTypeMathData(structural: Bool = false) throws -> Data {
        try stage(.resources) {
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
    private func openTypeTextData(_ face: OpenTypeTextFace) throws -> Data {
        try stage(.resources) {
            switch openTypeResources {
            case .packaged: return try OpenTypeMathResources.textData(face)
            case .supplied(let supplied):
                // Additional text families remain the explicitly pinned package faces.
                if !OpenTypeTextFace.stixFaces.contains(face) { return try OpenTypeMathResources.textData(face) }
                let role: HeadlessTextFace
                switch face { case .regular: role = .regular; case .italic: role = .italic
                case .bold: role = .bold; case .boldItalic: role = .boldItalic
                default: throw HeadlessFailure(.resources, "Unselected supplied text face") }
                guard let data = supplied.textFaces[role] else { throw HeadlessFailure(.resources, "Missing supplied STIX text face: \(role.rawValue)", code: .unsupportedFeature) }
                return data
            }
        }
    }
    private func kaTeXOwner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try KaTeXFontProvider(context: .w24EverydaySource, operatorSelection: registry.operatorDelimiterSelection(),
            tableSelection: registry.tableSelection(), authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }
    private func backend(_ output: HeadlessOutput) -> HeadlessBackend? {
        switch output { case .pdf(let b), .png(let b, _), .svg(let b): b; case .presentationMathML: nil }
    }
    private func requirePrepared(_ value: ResourcePreparationOutcome) throws {
        switch value { case .prepared: return
        case .unavailable(let d), .unsupported(let d), .failed(let d): throw HeadlessFailure(.resources, "Font preparation failed", diagnostics: d) }
    }
    private func requireLayout(_ value: NativeOutcome) throws -> LayoutResult {
        switch value { case .laidOut(let v): v
        case .unsupported(let d):
            // An unsupported outcome can also report an identity mismatch;
            // retain that distinction for the public diagnostic boundary.
            let code = d.first(where: { $0.code == .resourceMismatch || $0.code == .resourceExhausted })?.code ?? .unsupportedFeature
            throw HeadlessFailure(.layout, "Layout does not support this input", diagnostics: d, code: code)
        case .unavailable(let d), .rejected(let d), .failed(let d): throw HeadlessFailure(.layout, "Layout did not complete", diagnostics: d)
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
        case .svg:
            guard list.resources == drawingFonts.closure else { throw HeadlessFailure(.resources, "Display list/provider closure mismatch") }
            let frame = SVGRenderer.Viewport(width: viewport.size.width, height: viewport.size.height,
                baselineX: viewport.baseline.x, baselineY: viewport.baseline.y, scale: viewport.scale)
            let fg = SVGRenderer.Color(red: request.foreground.red, green: request.foreground.green, blue: request.foreground.blue, alpha: request.foreground.alpha)
            let bg = SVGRenderer.Color(red: request.background.red, green: request.background.green, blue: request.background.blue, alpha: request.background.alpha)
            bytes = try stage(.drawing) {
                try SVGRenderer.render(list, viewport: frame, foreground: fg, background: bg) { resource, size, glyph in
                    try SVGFontOutlines.resolve(resource, size: size, glyph: glyph, fonts: drawingFonts)
                }
            }
            media = "image/svg+xml"; pixels = nil; pdf = nil
        case .presentationMathML: throw HeadlessFailure(.output, "MathML has no native drawing stage")
        }
        testHooks?.beforePublication?()
        try cancelled()
        let frame = HeadlessViewport(width: viewport.size.width, height: viewport.size.height,
            baselineX: viewport.baseline.x, baselineY: viewport.baseline.y, pixelWidth: pixels?.0, pixelHeight: pixels?.1)
        return HeadlessResult(data: bytes, mediaType: media, stylesheet: nil, sourceDocument: layout.request.notation.draft.sources.primary, sourceProfile: profile, registry: registry,
            compilerProducer: producer, backend: backend(request.output), layoutProfile: list.profile, layoutProducer: list.producer,
            rendererRevision: media == "image/svg+xml" ? SVGRenderer.revision : QuartzRenderer.revision, fontResources: list.resources.fonts,
            metrics: list.metrics, viewport: frame, mathMLTarget: nil, mathMLProducer: nil,
            nativeLayout: layout, nativePDF: pdf)
    }
    private func cgColor(_ c: HeadlessColor) -> CGColor { CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha) }
    private func closeOwner(_ owner: any NativeFontAccess) throws {
        do { try owner.close(); testHooks?.ownerClosed?(true) }
        catch { testHooks?.ownerClosed?(false); throw error }
    }
    private func cancelled() throws { if withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) { throw HeadlessFailure(.cancelled, "Request cancelled") } }
    private func stage<T>(_ stage: HeadlessStage, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let failure as HeadlessFailure { throw failure }
        catch let failure as OpenTypeProjectionFailure { throw HeadlessFailure(stage, failure.message, code: failure.code) }
        catch let failure as SharedTextShapingFailure { throw HeadlessFailure(stage, failure.message, code: .unsupportedFeature) }
        catch { throw HeadlessFailure(stage, String(describing: error)) }
    }
}
