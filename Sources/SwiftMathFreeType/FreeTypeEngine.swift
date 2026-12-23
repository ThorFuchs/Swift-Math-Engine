import Foundation
import SwiftMathModel
import SwiftMathFontData
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathLayout
import SwiftMathOpenTypeResources
import SwiftMathSVG
import SwiftMathEngine

/// The one grammar's native route on FreeType, HarfBuzz and Cairo. It follows
/// FormulaRenderer's latest profile: the same compiler, layouts and route order,
/// with FreeType in place of Core Text and Cairo in place of Quartz.
///
/// The engine keeps its font owners between calls and is bound to the thread
/// that created it.
package final class FreeTypeEngine {
    package static let revision = "SM07.FreeType.Cairo.display-list.v1"
    package enum Backend: String, Sendable { case kaTeXFonts, stixTwo, ibmPlex }
    package enum Output: Sendable { case svg, pdf, png(pixelsPerPoint: Double) }
    package enum Stage: String, Sendable { case request, source, projection, resources, layout, drawing }
    package struct Failure: Error, Sendable {
        package let stage: Stage
        package let message: String
        package let diagnostics: [Diagnostic]
        init(_ stage: Stage, _ message: String, diagnostics: [Diagnostic] = []) {
            self.stage = stage; self.message = message; self.diagnostics = diagnostics
        }
    }
    package struct Rendered: Sendable {
        package let data: Data
        package let mediaType: String
        package let width, height, baseline, baselineX: Double
        package let fonts: [FontResource]
    }

    private let registry: RegistrySnapshot
    private let compiler: TeXCompiler
    private var kaTeX: FreeTypeKaTeXFonts?
    private var kaTeXSpaces: PreparedStyledTextSpaces?
    private var openType: [String: FreeTypeOpenTypeMath] = [:]
    private var textFaces: [String: TypographyTextFace] = [:]
    private var system: FreeTypeSystemFonts?

    package init() throws {
        registry = try RegistrySnapshot.everydaySourceShared()
        compiler = TeXCompiler(registry: registry)
    }

    deinit { try? close() }

    package func close() throws {
        var first: (any Error)?
        func attempt(_ body: () throws -> Void) { do { try body() } catch { if first == nil { first = error } } }
        if let kaTeX { attempt { try kaTeX.close() } }
        if let system { attempt { try system.close() } }
        for owner in openType.values { attempt { try owner.close() } }
        for face in textFaces.values { attempt { try face.close() } }
        kaTeX = nil; kaTeXSpaces = nil; system = nil; openType.removeAll(); textFaces.removeAll()
        if let first { throw first }
    }

    /// Compiles, lays out and draws one source into each requested output.
    package func render(_ source: String, mode: MathMode = .inline, backend: Backend, outputs: [Output],
                        pointSize: Double = 20, padding: Double = 2,
                        color: (Double, Double, Double, Double) = (0, 0, 0, 1), maxPixels: Int = 16_777_216) throws -> [Rendered] {
        try renderWithLayout(source, mode: mode, backend: backend, outputs: outputs, pointSize: pointSize, padding: padding,
                             color: color, maxPixels: maxPixels).outputs
    }

    /// The same, returning the layout that was drawn as well. With
    /// `systemFonts`, text characters that the selected fonts lack are drawn
    /// with installed fonts.
    package func renderWithLayout(_ source: String, mode: MathMode = .inline, backend: Backend, outputs: [Output],
                                  pointSize: Double = 20, padding: Double = 2,
                                  color: (Double, Double, Double, Double) = (0, 0, 0, 1),
                                  background: (Double, Double, Double, Double) = (0, 0, 0, 0),
                                  maxPixels: Int = 16_777_216, documentID: String = "math", revision: UInt64 = 0,
                                  budgets: EngineBudgets = .init(),
                                  options: RenderOptions = .init(),
                                  systemFonts: Bool = false) throws -> (layout: LayoutResult, outputs: [Rendered]) {
        guard padding.isFinite, (0...1024).contains(padding), !outputs.isEmpty, outputs.count <= 8,
              [color.0, color.1, color.2, color.3, background.0, background.1, background.2, background.3]
                .allSatisfy({ $0.isFinite && (0...1).contains($0) }),
              (1...67_108_864).contains(maxPixels) else {
            throw Failure(.request, "Invalid padding, color, output list or pixel limit")
        }
        for output in outputs {
            if case .png(let scale) = output, !scale.isFinite || scale <= 0 || scale > 8 {
                throw Failure(.request, "PNG pixels-per-point must be finite and in (0, 8]")
            }
        }
        let document = SourceDocument(key: .init(documentID: documentID, revision: revision), text: source, profile: .katex0191)
        return try layout(document, mode: mode, backend: backend, pointSize: pointSize, budgets: budgets, options: options,
                          systemFonts: systemFonts) { layout, outline in
            (layout, try draw(layout.displayList, padding: padding, color: color, background: background, outputs: outputs,
                              maxPixels: maxPixels, outline: outline))
        }
    }

    /// Compiles and lays out one source, as FormulaRenderer.renderLatest does.
    package func layout(_ source: String, mode: MathMode = .inline, backend: Backend, pointSize: Double = 20) throws -> LayoutResult {
        let document = SourceDocument(key: .init(documentID: "math", revision: 0), text: source, profile: .katex0191)
        return try layout(document, mode: mode, backend: backend, pointSize: pointSize, budgets: .init()) { layout, _ in layout }
    }

    private typealias Outline = (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]

    private func layout<T>(_ source: SourceDocument, mode: MathMode, backend: Backend, pointSize: Double,
                           budgets: EngineBudgets, options: RenderOptions = .init(), systemFonts: Bool = false,
                           body: (LayoutResult, Outline) throws -> T) throws -> T {
        guard pointSize.isFinite, (1...512).contains(pointSize) else { throw Failure(.request, "Invalid point size") }
        let size = try DrawingPoints(pointSize)
        let document = try compile(source, mode: mode, budgets: budgets, options: options)
        // One layout per backend for every formula, with or without text (ADR 0001, phase B).
        switch backend {
        case .kaTeXFonts:
            let fonts = try kaTeXFonts()
            let spaces = try stage(.resources) { try kaTeXTextSpaces(fonts) }
            let fallback = systemFonts ? systemFontOwner() : nil
            let outcome = try stage(.layout) {
                try KaTeXLayout(metrics: fonts.metrics).layoutWithText(document, spaces: spaces, nominalSize: size, fallback: fallback?.fallback)
            }
            return try body(requireLayout(outcome), Self.outline(fonts.outline, fallback))
        case .stixTwo, .ibmPlex:
            // The text faces are opened only when the formula has text; without
            // text the same layout draws with the math face alone.
            let face: OpenTypeMathFace = backend == .stixTwo ? .stixTwo : .ibmPlex
            if document.draft.nodes.contains(where: { $0.textIntent != nil }) {
                return try sharedText(document, face: face, size: size, fallback: systemFonts ? systemFontOwner() : nil, body: body)
            }
            return try openTypeMath(document, face: face, size: size, body: body)
        }
    }

    private func openTypeMath<T>(_ document: ValidatedNotationDocument, face: OpenTypeMathFace,
                                 size: DrawingPoints, body: (LayoutResult, Outline) throws -> T) throws -> T {
        let profile = LayoutProfile.openTypeSharedText
        let projection = try stage(.projection) { try OpenTypeSemanticProjector().project(document, profile: profile) }
        let owner = try openTypeMath(face, profile)
        let request = try stage(.layout) { try LayoutRequest(notation: document, profile: profile, nominalSize: size, resources: owner.closure) }
        let gate = try stage(.resources) { try owner.renewGate() }
        try stage(.resources) { try gate.begin(token: .init(id: "math", generation: 0), request: request) }
        defer { try? gate.end() }
        let layout = try stage(.layout) { try OpenTypeLayout(metrics: owner.metrics, projection: projection, requestGate: gate) }
        let outcome = try stage(.layout) { try layout.layout(request) }
        return try body(requireLayout(outcome), owner.outline)
    }

    private func compile(_ document: SourceDocument, mode: MathMode, budgets: EngineBudgets,
                         options: RenderOptions) throws -> ValidatedNotationDocument {
        let request = try stage(.source) {
            try CompileRequest(sources: .init(primary: document), registry: registry.identity, mode: mode, budgets: budgets,
                               options: options)
        }
        let availability = try stage(.source) { try MathEngine(compiler: compiler).compile(request) }
        switch availability {
        case .completed(.compiled(let value)): return value
        case .completed(.rejected(let diagnostics)), .unavailable(let diagnostics):
            throw Failure(.source, "Source compilation failed", diagnostics: diagnostics)
        case .completed(.notRun): throw Failure(.source, "Compiler did not run")
        }
    }

    private func sharedText<T>(_ document: ValidatedNotationDocument, face mathFace: OpenTypeMathFace, size: DrawingPoints,
                               fallback: FreeTypeSystemFonts?, body: (LayoutResult, Outline) throws -> T) throws -> T {
        let profile = LayoutProfile.openTypeSharedText
        let projection = try stage(.projection) { try SharedOpenTypeTextProjector().project(document, profile: profile) }
        let math = try openTypeMath(mathFace, profile)
        var faces: [OpenTypeTextFace: TypographyTextFace] = [:]
        for face in mathFace.textFaces { faces[face] = try textFace(face, size: size) }
        let closure = try stage(.resources) {
            try FontClosure(resolution: .openTypeSharedMathText(math.metrics.identity),
                            fonts: [math.metrics.identity.font] + mathFace.textFaces.map { try $0.resource() }, stage: .observed)
        }
        let token = RequestToken(id: "math", generation: 0)
        let mathRequest = try stage(.layout) { try LayoutRequest(notation: document, profile: profile, nominalSize: size, resources: math.closure) }
        let request = try stage(.layout) { try LayoutRequest(notation: document, profile: profile, nominalSize: size, resources: closure) }
        let gate = try stage(.resources) { try math.renewGate() }
        try stage(.resources) { try gate.begin(token: token, request: mathRequest) }
        defer { try? gate.end() }
        let prepared = try stage(.projection) {
            try SharedTextRunPreparer.prepare(projection, request: request, mathRequest: mathRequest, token: token,
                                              math: math.metrics, mathFace: mathFace, size: size,
                                              fallback: fallback?.fallback) { face, text in
                guard let shaper = faces[face] else { throw ContractError.invalid("Missing selected shared text face") }
                return try shaper.shape(text)
            }
        }
        let layout = try stage(.layout) { try OpenTypeSharedTextLayout(metrics: math.metrics, requestGate: gate) }
        let result = try stage(.layout) { try layout.layout(prepared, projection: projection) }
        return try body(result) { resource, pointSize, glyph in
            if resource == math.metrics.identity.font { return try math.outline(resource, pointSize, glyph) }
            if let fallback, resource.id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix) {
                return try fallback.outline(resource, pointSize, glyph)
            }
            for (face, shaper) in faces where try face.resource() == resource { return try shaper.outline(size: pointSize, glyph: glyph) }
            throw ContractError.invalid("Unknown combined font identity")
        }
    }

    // MARK: Owners

    private func systemFontOwner() -> FreeTypeSystemFonts {
        if let system { return system }
        let owner = FreeTypeSystemFonts()
        system = owner
        return owner
    }
    /// Outlines from the selected fonts, and from installed fonts for the
    /// system font identities.
    private static func outline(_ selected: @escaping Outline, _ system: FreeTypeSystemFonts?) -> Outline {
        guard let system else { return selected }
        return { resource, size, glyph in
            resource.id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix)
                ? try system.outline(resource, size, glyph) : try selected(resource, size, glyph)
        }
    }

    private func kaTeXFonts() throws -> FreeTypeKaTeXFonts {
        if let kaTeX { return kaTeX }
        let fonts = try stage(.resources) { try FreeTypeKaTeXFonts(selections: RegistrySnapshot.everydayOwnerSelectionsShared()) }
        kaTeX = fonts
        return fonts
    }
    private func kaTeXTextSpaces(_ fonts: FreeTypeKaTeXFonts) throws -> PreparedStyledTextSpaces {
        if let kaTeXSpaces { return kaTeXSpaces }
        let spaces = try fonts.sharedTextSpaces()
        kaTeXSpaces = spaces
        return spaces
    }
    private func openTypeMath(_ face: OpenTypeMathFace, _ profile: LayoutProfile) throws -> FreeTypeOpenTypeMath {
        let key = face.rawValue + "/" + profile.rawValue
        if let owner = openType[key] { return owner }
        let owner = try stage(.resources) { try FreeTypeOpenTypeMath(face: face, profile: profile) }
        openType[key] = owner
        return owner
    }
    private func textFace(_ face: OpenTypeTextFace, size: DrawingPoints) throws -> TypographyTextFace {
        let key = face.rawValue + "@" + String(size.value)
        if let shaper = textFaces[key] { return shaper }
        let shaper = try stage(.resources) { try TypographyTextFace(bytes: OpenTypeMathResources.textData(face), face: face, size: size) }
        textFaces[key] = shaper
        return shaper
    }

    // MARK: Output

    private func draw(_ list: DisplayList, padding: Double, color: (Double, Double, Double, Double),
                      background: (Double, Double, Double, Double), outputs: [Output], maxPixels: Int, outline: Outline) throws -> [Rendered] {
        let frame = try stage(.drawing) { try FormulaViewportGeometry(metrics: list.metrics, padding: padding) }
        guard frame.width > 0, frame.height > 0, frame.width <= 65_536, frame.height <= 65_536 else {
            throw Failure(.drawing, "Invalid output frame")
        }
        return try outputs.map { output in
            let data: Data, mediaType: String
            switch output {
            case .svg:
                data = try stage(.drawing) {
                    try SVGRenderer.render(list, viewport: .init(width: frame.width, height: frame.height,
                                                                 baselineX: frame.baselineX, baselineY: frame.baselineY),
                                           foreground: .init(red: color.0, green: color.1, blue: color.2, alpha: color.3),
                                           background: .init(red: background.0, green: background.1, blue: background.2, alpha: background.3),
                                           outline: outline)
                }
                mediaType = "image/svg+xml"
            case .pdf:
                data = try stage(.drawing) {
                    try CairoDisplayListRenderer.render(list, frame: frame, color: color, format: .pdf, maxPixels: maxPixels, outline: outline)
                }
                mediaType = "application/pdf"
            case .png(let scale):
                data = try stage(.drawing) {
                    try CairoDisplayListRenderer.render(list, frame: frame, color: color, background: background, format: .png(pixelsPerPoint: scale),
                                                        maxPixels: maxPixels, outline: outline)
                }
                mediaType = "image/png"
            }
            return Rendered(data: data, mediaType: mediaType, width: frame.width, height: frame.height,
                            baseline: frame.baselineY, baselineX: frame.baselineX, fonts: list.resources.fonts)
        }
    }

    private func requireLayout(_ outcome: NativeOutcome) throws -> LayoutResult {
        switch outcome {
        case .laidOut(let value): return value
        case .unavailable(let d), .unsupported(let d), .rejected(let d), .failed(let d):
            throw Failure(.layout, "Layout did not complete", diagnostics: d)
        case .notImplemented: throw Failure(.layout, "Layout is not implemented for this input")
        }
    }
    private func stage<T>(_ stage: Stage, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let failure as Failure { throw failure }
        catch { throw Failure(stage, ContractError.message(for: error)) }
    }
}
