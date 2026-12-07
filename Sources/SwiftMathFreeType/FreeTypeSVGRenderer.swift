import Foundation
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathLayout
import RhoeMathNotation
import SwiftMathSVG

/// Resolves an authenticated compilation through the existing layout and SVG serializer.
package enum FreeTypeSVGRenderer {
    package struct Result {
        package let data: Data
        package let width, height, baseline: Double
        package let fonts: [FontResource]
    }

    package static func kaTeX(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                              pointSize: Double, padding: Double, color: (Double, Double, Double, Double)) throws -> Result {
        guard compilation.request.selection == .sharedV15,
              compilation.request.compile.registry == registry.identity,
              pointSize.isFinite, (1...512).contains(pointSize),
              padding.isFinite, (0...1024).contains(padding),
              [color.0, color.1, color.2, color.3].allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
            throw ContractError.invalid("Invalid shared layout request")
        }
        let owner = try FreeTypeKaTeXOwner(registry: registry)
        return try withOwner({
            let spaces = try owner.prepareSharedTextSpaces()
            let outcome = try KaTeXLayout(metrics: owner.metrics).layoutSharedMacro(
                compilation, spaces: spaces, nominalSize: DrawingPoints(pointSize))
            guard case .laidOut(let layout) = outcome else { throw ContractError.invalid("KaTeX layout did not complete: \(outcome)") }
            let list = layout.displayList
            guard list.resources == owner.closure else { throw ContractError.invalid("Display list/provider closure mismatch") }
            let result = try render(list, padding: padding, color: color) { resource, size, glyph in
                guard owner.closure.fonts.contains(resource) else { throw ContractError.invalid("SVG font identity mismatch") }
                return try owner.face(for: resource.id).observe(glyph: glyph, pointSize: size).path
            }
            return result
        }, close: { try owner.close() })
    }
    package static func openType(compilation: AuthenticatedMacroCompilation, registry: RegistrySnapshot,
                                 pointSize: Double, padding: Double, color: (Double, Double, Double, Double)) throws -> Result {
        guard compilation.request.selection == .sharedV15, compilation.request.compile.registry == registry.identity,
              pointSize.isFinite, (1...512).contains(pointSize), padding.isFinite, (0...1024).contains(padding),
              [color.0, color.1, color.2, color.3].allSatisfy({ $0.isFinite && (0...1).contains($0) }),
              !compilation.inspection.draft.nodes.contains(where: { $0.textIntent != nil }) else {
            throw ContractError.invalid("Invalid or unsupported shared OpenType layout request")
        }
        let projection = try OpenTypeSemanticProjector().projectMacro(compilation)
        let owner = try FreeTypeOpenTypeOwner(profile: compilation.request.selection.openTypeProfile)
        return try withOwner({
            let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                            nominalSize: DrawingPoints(pointSize), resources: owner.closure, overflow: .unbounded)
            let key = compilation.request.compile.sources.primary.key
            try owner.begin(request, token: RequestToken(id: key.documentID, generation: key.revision))
            let layout = try OpenTypeLayout(metrics: owner.metrics, projection: projection, requestGate: owner.gate)
            let outcome = try layout.layout(request)
            guard case .laidOut(let result) = outcome else { throw ContractError.invalid("OpenType layout did not complete: \(outcome)") }
            let list = result.displayList
            guard list.resources == owner.closure else { throw ContractError.invalid("Display list/provider closure mismatch") }
            let output = try render(list, padding: padding, color: color) { resource, size, glyph in
                try owner.outline(resource: resource, size: size, glyph: glyph)
            }
            try owner.finish()
            return output
        }, close: { try owner.close() })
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
                               outline: (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]) throws -> Result {
        let frame = try FormulaViewportGeometry(metrics: list.metrics, padding: padding)
        guard frame.width > 0, frame.height > 0, frame.width <= 65_536, frame.height <= 65_536 else {
            throw ContractError.invalid("Invalid output frame")
        }
        let viewport = SVGRenderer.Viewport(width: frame.width, height: frame.height,
            baselineX: frame.baselineX, baselineY: frame.baselineY)
        let foreground = SVGRenderer.Color(red: color.0, green: color.1, blue: color.2, alpha: color.3)
        let background = SVGRenderer.Color(red: 0, green: 0, blue: 0, alpha: 0)
        let data = try SVGRenderer.render(list, viewport: viewport, foreground: foreground, background: background, outline: outline)
        return Result(data: data, width: frame.width, height: frame.height, baseline: frame.baselineY, fonts: list.resources.fonts)
    }

}
