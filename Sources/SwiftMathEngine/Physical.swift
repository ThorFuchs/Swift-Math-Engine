import Foundation
import RhoeMathNotation
import RhoeMathModel
#if canImport(RhoeMathHeadless)
import RhoeMathHeadless
#elseif canImport(SwiftMathFreeType)
import SwiftMathFreeType
#endif

public enum MathLayoutProfile: Sendable { case kaTeXCompatible, openTypeMath }
public enum MathTextFace: String, Hashable, Sendable { case regular, italic, bold, boldItalic }
/// The application supplies bytes; the current renderer verifies them against its pinned font identities.
public protocol MathFontProvider: Sendable {
    func mathFontData() throws -> Data
    func textFontData(for face: MathTextFace) throws -> Data?
}
public extension MathFontProvider { func textFontData(for face: MathTextFace) throws -> Data? { nil } }
/// sRGB components in the closed range 0...1; validated when rendering.
public struct MathColor: Sendable {
    public let red: Double, green: Double, blue: Double, alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    public static let black = Self(red: 0, green: 0, blue: 0)
}
public struct MathLayoutOptions: Sendable {
    public var profile: MathLayoutProfile = .openTypeMath
    public var pointSize: Double = 20
    public var padding: Double = 2
    /// Drawing width, in points, for a display expression.
    /// Padding is additional. Insufficient width returns an unsupported error.
    public var availableWidth: Double? = nil
    public var foreground: MathColor = .black
    public var maxPixels: Int = 16_777_216
    public var fontProvider: (any MathFontProvider)? = nil
    public init() {}
}
public enum MathPhysicalOutput: Sendable { case svg, pdf, png(pixelsPerPoint: Double) }
public struct MathFontIdentifier: Sendable, Equatable {
    public let id: String
    public let sha256: String
    public let faceIndex: UInt32
    public let postScriptName: String
}
public struct MathRenderedOutput: Sendable {
    public let data: Data
    public let mediaType: String
    public let width: Double
    public let height: Double
    public let baseline: Double
    public let fonts: [MathFontIdentifier]
}

extension MathEngine {
    private func checkedEquationWidth(_ expression: CompiledMath, options: MathLayoutOptions) throws -> Double? {
        guard let width = options.availableWidth else { return nil }
        guard width.isFinite, width > 0, width <= 65_536 else { throw MathOutputError(.failed, "Available width must be finite and in (0, 65536]") }
        guard expression.options.mode == .display, case .macro(let compilation) = expression.storage else {
            throw MathOutputError(.unsupported, "Available width requires a display expression")
        }
        _ = compilation
        return width
    }

    /// Requested outputs are drawn from one layout while native resources remain owned by the engine.
    public func withLayout<T>(_ expression: CompiledMath, options: MathLayoutOptions = .init(),
                              outputs: [MathPhysicalOutput], _ body: ([MathRenderedOutput]) throws -> T) throws -> T {
        #if canImport(RhoeMathHeadless)
        let values = try nativeResults(expression, options: options, outputs: outputs)
        let snapshots = try values.map { value -> MathRenderedOutput in
            guard let viewport = value.viewport else { throw MathOutputError(.failed, "Native viewport is missing") }
            return .init(data: value.data, mediaType: value.mediaType, width: viewport.width,
                         height: viewport.height, baseline: viewport.baselineY,
                         fonts: value.fontResources.map { .init(id: $0.id.rawValue, sha256: $0.binarySHA256.hex, faceIndex: $0.faceIndex, postScriptName: $0.postScriptName) })
        }
        return try body(snapshots)
        #elseif canImport(SwiftMathFreeType)
        let equationWidth = try checkedEquationWidth(expression, options: options)
        guard !outputs.isEmpty, outputs.count <= 8 else { throw MathOutputError(.failed, "One to eight outputs are required") }
        if options.fontProvider != nil && options.profile != .openTypeMath {
            throw MathOutputError(.unsupported, "Custom KaTeX fonts are not supported")
        }
        guard case .macro(let compilation) = expression.storage else {
            throw MathOutputError(.unsupported, "Physical output currently requires source macro mode")
        }
        guard (1...67_108_864).contains(options.maxPixels) else {
            throw MathOutputError(.failed, "Invalid pixel limit")
        }
        if withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) {
            throw MathOutputError(.failed, "Request cancelled")
        }
        let snapshots: [MathRenderedOutput]
        do {
            let color = (options.foreground.red, options.foreground.green, options.foreground.blue, options.foreground.alpha)
            let customMathData = try options.fontProvider?.mathFontData()
            var customTextData: [OpenTypeTextFace: Data] = [:]
            if let provider = options.fontProvider {
                for face in [MathTextFace.regular, .italic, .bold, .boldItalic] {
                    if let data = try provider.textFontData(for: face), let native = OpenTypeTextFace(rawValue: face.rawValue) { customTextData[native] = data }
                }
            }
            let requested: [FreeTypeSVGRenderer.Output] = outputs.map {
                switch $0 {
                case .svg: .svg
                case .pdf: .pdf
                case .png(let scale): .png(pixelsPerPoint: scale)
                }
            }
            let values = try options.profile == .kaTeXCompatible
                ? FreeTypeSVGRenderer.kaTeX(compilation: compilation, registry: expression.registry, pointSize: options.pointSize,
                                            padding: options.padding, color: color, outputs: requested, maxPixels: options.maxPixels, equationWidth: equationWidth)
                : FreeTypeSVGRenderer.openType(compilation: compilation, registry: expression.registry, pointSize: options.pointSize,
                                               padding: options.padding, color: color, outputs: requested, maxPixels: options.maxPixels, equationWidth: equationWidth, customMathData: customMathData, customTextData: customTextData)
            snapshots = values.map { value in
                MathRenderedOutput(data: value.data, mediaType: value.mediaType, width: value.width,
                    height: value.height, baseline: value.baseline,
                    fonts: value.fonts.map { .init(id: $0.id.rawValue, sha256: $0.binarySHA256.hex, faceIndex: $0.faceIndex, postScriptName: $0.postScriptName) })
            }
        } catch let error as MathOutputError { throw error }
        catch let error as FreeTypeSVGRenderer.LayoutFailure {
            switch error.outcome {
            case .unavailable(let diagnostics):
                throw MathOutputError(.unavailable, "Layout is unavailable", diagnostics: diagnostics.map(MathDiagnostic.init))
            case .unsupported(let diagnostics):
                throw MathOutputError(.unsupported, "Layout does not support this expression", diagnostics: diagnostics.map(MathDiagnostic.init))
            case .rejected(let diagnostics), .failed(let diagnostics):
                throw MathOutputError(.failed, "Layout did not complete", diagnostics: diagnostics.map(MathDiagnostic.init))
            case .notImplemented:
                throw MathOutputError(.unavailable, "Layout is not implemented")
            case .laidOut:
                throw MathOutputError(.failed, "Unexpected completed layout failure")
            }
        }
        catch let error as OpenTypeProjectionFailure {
            throw MathOutputError(error.code == .unsupportedFeature ? .unsupported : .failed, error.message)
        } catch let error as SharedTextShapingFailure {
            throw MathOutputError(.unsupported, error.message)
        } catch { throw MathOutputError(.failed, String(describing: error)) }
        if withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) {
            throw MathOutputError(.failed, "Request cancelled")
        }
        return try body(snapshots)
        #else
        throw MathOutputError(.unavailable, "Physical rendering is unavailable on this platform")
        #endif
    }
    public func svg(_ expression: CompiledMath, options: MathLayoutOptions = .init()) throws -> String {
        let data = try withLayout(expression, options: options, outputs: [.svg]) { $0[0].data }
        guard let value = String(data: data, encoding: .utf8) else { throw MathOutputError(.failed, "SVG is not UTF-8") }
        return value
    }
    public func pdf(_ expression: CompiledMath, options: MathLayoutOptions = .init()) throws -> Data {
        try withLayout(expression, options: options, outputs: [.pdf]) { $0[0].data }
    }
    public func png(_ expression: CompiledMath, options: MathLayoutOptions = .init(), pixelsPerPoint: Double = 2) throws -> Data {
        try withLayout(expression, options: options, outputs: [.png(pixelsPerPoint: pixelsPerPoint)]) { $0[0].data }
    }

    #if canImport(RhoeMathHeadless)
    package func nativeResults(_ expression: CompiledMath, options: MathLayoutOptions,
                               outputs: [MathPhysicalOutput]) throws -> [HeadlessResult] {
        let equationWidth = try checkedEquationWidth(expression, options: options)
        guard case .macro(let compilation) = expression.storage else {
            throw MathOutputError(.unsupported, "Physical output currently requires source macro mode")
        }
        let backend: HeadlessBackend = options.profile == .openTypeMath ? .openType : .kaTeXFonts
        let requested: [HeadlessOutput] = outputs.map {
            switch $0 { case .svg: .svg(backend); case .pdf: .pdf(backend); case .png(let scale): .png(backend, pixelsPerPoint: scale) }
        }
        guard let first = requested.first else { throw MathOutputError(.failed, "At least one output is required") }
        let resources: HeadlessOpenTypeResources
        if let provider = options.fontProvider {
            guard backend == .openType else { throw MathOutputError(.unsupported, "Custom KaTeX fonts are not supported") }
            var faces: [HeadlessTextFace: Data] = [:]
            for face in [MathTextFace.regular, .italic, .bold, .boldItalic] {
                if let data = try provider.textFontData(for: face), let native = HeadlessTextFace(rawValue: face.rawValue) { faces[native] = data }
            }
            resources = .supplied(.init(math: try provider.mathFontData(), textFaces: faces))
        } else { resources = .packaged }
        let request = HeadlessRequest(source: expression.source, documentID: expression.options.documentID,
            revision: expression.options.revision, input: .sharedV15,
            mode: expression.options.mode == .inline ? .inline : .display, output: first,
            pointSize: options.pointSize, padding: options.padding,
            foreground: .init(red: options.foreground.red, green: options.foreground.green, blue: options.foreground.blue, alpha: options.foreground.alpha),
            maxPixels: options.maxPixels,
            budgets: expression.options.limits.internalValue, equationWidth: equationWidth)
        do { return try HeadlessEngine(openTypeResources: resources).renderSharedCompilation(compilation, request: request, outputs: requested) }
        catch let failure as HeadlessFailure {
            throw MathOutputError(failure.code == .unsupportedFeature ? .unsupported : .failed, failure.message, diagnostics: failure.diagnostics.map(MathDiagnostic.init))
        }
        catch { throw MathOutputError(.failed, String(describing: error)) }
    }
    #endif
}
