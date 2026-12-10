import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathCatalog
import RhoeMathLayout
import RhoeMathNotation
import SwiftMathSVG

/// Resolves an authenticated compilation through the existing layout and display list.
package enum FreeTypeSVGRenderer {
    package enum Output { case svg, pdf, png(pixelsPerPoint: Double) }
    package struct LayoutFailure: Error { package let outcome: NativeOutcome }
    package struct Result {
        package let data: Data
        package let mediaType: String
        package let width, height, baseline: Double
        package let fonts: [FontResource]
    }

    package static func kaTeX(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                              pointSize: Double, padding: Double, color: (Double, Double, Double, Double)) throws -> Result {
        try kaTeX(compilation: compilation, registry: registry, pointSize: pointSize, padding: padding,
                  color: color, outputs: [.svg], maxPixels: 16_777_216)[0]
    }
    package static func kaTeX(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                              pointSize: Double, padding: Double, color: (Double, Double, Double, Double),
                              outputs: [Output], maxPixels: Int, equationWidth: Double? = nil) throws -> [Result] {
        try validate(compilation, registry: registry, pointSize: pointSize, padding: padding, color: color, outputs: outputs, maxPixels: maxPixels)
        let owner = try FreeTypeKaTeXOwner(registry: registry)
        return try withOwner({
            let spaces = try owner.prepareSharedTextSpaces()
            let outcome = try KaTeXLayout(metrics: owner.metrics).layoutSharedMacro(
                compilation, spaces: spaces, nominalSize: DrawingPoints(pointSize), equationWidth: equationWidth.map { try DrawingPoints($0) })
            guard case .laidOut(let layout) = outcome else { throw LayoutFailure(outcome: outcome) }
            let list = layout.displayList
            guard list.resources == owner.closure else { throw ContractError.invalid("Display list/provider closure mismatch") }
            return try render(list, padding: padding, color: color, outputs: outputs, maxPixels: maxPixels) { resource, size, glyph in
                guard owner.closure.fonts.contains(resource) else { throw ContractError.invalid("Font identity mismatch") }
                return try owner.face(for: resource.id).observe(glyph: glyph, pointSize: size).path
            }
        }, close: { try owner.close() })
    }

    package static func openType(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                                 pointSize: Double, padding: Double, color: (Double, Double, Double, Double)) throws -> Result {
        try openType(compilation: compilation, registry: registry, pointSize: pointSize, padding: padding,
                     color: color, outputs: [.svg], maxPixels: 16_777_216)[0]
    }
    package static func openType(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                                 pointSize: Double, padding: Double, color: (Double, Double, Double, Double),
                                 outputs: [Output], maxPixels: Int, equationWidth: Double? = nil, customMathData: Data? = nil,
                                 customTextData: [OpenTypeTextFace: Data] = [:]) throws -> [Result] {
        try validate(compilation, registry: registry, pointSize: pointSize, padding: padding, color: color, outputs: outputs, maxPixels: maxPixels)
        let candidate = try customMathData.map { try CustomOpenTypeMathFont(bytes: $0) }
        let custom = candidate?.identity.font.binarySHA256.hex == OpenTypeMathContract.fontSHA256 ? nil : candidate
        if custom != nil && compilation.inspection.draft.nodes.contains(where: { $0.fontRecipe.map(StyledDigitContract.admits) == true }) {
            throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "This styled-digit face is not yet supported with a custom math font")
        }
        if compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil || $0.fontRecipe.map(StyledDigitContract.admits) == true }) {
            return try openTypeText(compilation: compilation, registry: registry, pointSize: pointSize, padding: padding,
                                    color: color, outputs: outputs, maxPixels: maxPixels, equationWidth: equationWidth,
                                    custom: custom, customMathData: customMathData, customTextData: customTextData)
        }
        let projection = try OpenTypeSemanticProjector().projectMacro(compilation)
        let owner = try FreeTypeOpenTypeOwner(profile: compilation.request.selection.openTypeProfile, custom: custom, bytes: custom == nil ? nil : customMathData)
        return try withOwner({
            let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                            nominalSize: DrawingPoints(pointSize), resources: owner.closure, overflow: .unbounded,
                                            equationWidth: equationWidth.map { try DrawingPoints($0) })
            let key = compilation.request.compile.sources.primary.key
            try owner.begin(request, token: RequestToken(id: key.documentID, generation: key.revision))
            let layout = try OpenTypeLayout(metrics: owner.metrics, projection: projection, requestGate: owner.gate)
            let outcome = try layout.layout(request)
            guard case .laidOut(let result) = outcome else { throw LayoutFailure(outcome: outcome) }
            let list = result.displayList
            guard list.resources == owner.closure else { throw ContractError.invalid("Display list/provider closure mismatch") }
            let results = try render(list, padding: padding, color: color, outputs: outputs, maxPixels: maxPixels) { resource, size, glyph in
                try owner.outline(resource: resource, size: size, glyph: glyph)
            }
            try owner.finish()
            return results
        }, close: { try owner.close() })
    }

    private static func openTypeText(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot, pointSize: Double, padding: Double,
                                     color: (Double, Double, Double, Double), outputs: [Output], maxPixels: Int, equationWidth: Double?,
                                     custom: CustomOpenTypeMathFont?, customMathData: Data?, customTextData: [OpenTypeTextFace: Data]) throws -> [Result] {
        let projection = try SharedOpenTypeTextProjector().project(compilation)
        let size = try DrawingPoints(pointSize)
        let needsDigits = compilation.inspection.draft.nodes.contains { $0.fontRecipe.map(StyledDigitContract.admits) == true }
        let owner = try FreeTypeOpenTypeTextOwner(profile: compilation.request.selection.openTypeProfile, size: size, registry: registry,
                                                  needsDigits: needsDigits, custom: custom, customMathData: customMathData, customTextData: customTextData)
        return try withOwner({
            let key = compilation.request.compile.sources.primary.key
            let prepared = try owner.prepare(projection, size: size, token: RequestToken(id: key.documentID, generation: key.revision), equationWidth: equationWidth.map { try DrawingPoints($0) })
            let layout = try OpenTypeSharedTextLayout(metrics: owner.math.metrics, requestGate: owner.math.gate)
            let result = try layout.layout(prepared, projection: projection)
            let list = result.displayList
            guard list.resources == owner.closure else { throw ContractError.invalid("Combined display list/provider mismatch") }
            let values = try render(list, padding: padding, color: color, outputs: outputs, maxPixels: maxPixels) { resource, size, glyph in
                try owner.outline(resource: resource, size: size, glyph: glyph)
            }
            try owner.finish()
            return values
        }, close: { try owner.close() })
    }

    private static func validate(_ compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                                 pointSize: Double, padding: Double, color: (Double, Double, Double, Double),
                                 outputs: [Output], maxPixels: Int) throws {
        guard compilation.request.selection == .sharedV15, compilation.request.compile.registry == registry.identity,
              pointSize.isFinite, (1...512).contains(pointSize), padding.isFinite, (0...1024).contains(padding),
              [color.0, color.1, color.2, color.3].allSatisfy({ $0.isFinite && (0...1).contains($0) }),
              !outputs.isEmpty, outputs.count <= 8, (1...67_108_864).contains(maxPixels) else {
            throw ContractError.invalid("Invalid shared layout request")
        }
        for output in outputs {
            if case .png(let scale) = output, !scale.isFinite || scale <= 0 || scale > 8 {
                throw ContractError.invalid("PNG pixels-per-point must be finite and in (0, 8]")
            }
        }
    }

    private static func withOwner<T>(_ work: () throws -> T, close: () throws -> Void) throws -> T {
        let value: T
        do { value = try work() }
        catch {
            let original = error
            do { try close() }
            catch { throw ContractError.invalid("Operation failed: \(original); font cleanup failed: \(error)") }
            throw original
        }
        try close()
        return value
    }

    private static func render(_ list: DisplayList, padding: Double, color: (Double, Double, Double, Double),
                               outputs: [Output], maxPixels: Int,
                               outline: (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]) throws -> [Result] {
        let frame = try FormulaViewportGeometry(metrics: list.metrics, padding: padding)
        guard frame.width > 0, frame.height > 0, frame.width <= 65_536, frame.height <= 65_536 else {
            throw ContractError.invalid("Invalid output frame")
        }
        return try outputs.map { output in
            let data: Data
            let mediaType: String
            switch output {
            case .svg:
                let viewport = SVGRenderer.Viewport(width: frame.width, height: frame.height,
                    baselineX: frame.baselineX, baselineY: frame.baselineY)
                let foreground = SVGRenderer.Color(red: color.0, green: color.1, blue: color.2, alpha: color.3)
                let background = SVGRenderer.Color(red: 0, green: 0, blue: 0, alpha: 0)
                data = try SVGRenderer.render(list, viewport: viewport, foreground: foreground, background: background, outline: outline)
                mediaType = "image/svg+xml"
            case .pdf:
                data = try CairoDisplayListRenderer.render(list, frame: frame, color: color, format: .pdf,
                                                           maxPixels: maxPixels, outline: outline)
                mediaType = "application/pdf"
            case .png(let scale):
                data = try CairoDisplayListRenderer.render(list, frame: frame, color: color, format: .png(pixelsPerPoint: scale),
                                                           maxPixels: maxPixels, outline: outline)
                mediaType = "image/png"
            }
            return Result(data: data, mediaType: mediaType, width: frame.width, height: frame.height,
                          baseline: frame.baselineY, fonts: list.resources.fonts)
        }
    }
}
