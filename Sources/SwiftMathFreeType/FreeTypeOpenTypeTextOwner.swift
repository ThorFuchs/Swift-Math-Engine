import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathNotation
import RhoeMathOpenTypeResources

/// Owns the existing math provider and four verified text faces for one request.
package final class FreeTypeOpenTypeTextOwner {
    package let math: FreeTypeOpenTypeOwner
    package let closure: FontClosure
    private let faces: [OpenTypeTextFace: HarfBuzzTextFace]
    private var active = false

    package init(profile: LayoutProfile, size: DrawingPoints) throws {
        let math = try FreeTypeOpenTypeOwner(profile: profile)
        do {
            var faces: [OpenTypeTextFace: HarfBuzzTextFace] = [:]
            for face in OpenTypeTextFace.allCases {
                faces[face] = try HarfBuzzTextFace(bytes: OpenTypeMathResources.stixTextData(face), face: face, size: size)
            }
            let closure = try FontClosure(resolution: .openTypeSharedMathText(math.metrics.identity),
                                          fonts: [math.metrics.identity.font] + OpenTypeTextFace.allCases.map { try $0.resource() }, stage: .observed)
            self.math = math; self.faces = faces; self.closure = closure
        } catch { try? math.close(); throw error }
    }

    package func prepare(_ projection: SharedOpenTypeTextProjection, size: DrawingPoints, token: RequestToken) throws -> PreparedOpenTypeSharedText {
        let compilation = projection.compilation
        let mathRequest = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                            nominalSize: size, resources: math.closure, overflow: .unbounded)
        try math.begin(mathRequest, token: token); active = true
        let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                        nominalSize: size, resources: closure, overflow: .unbounded)
        return try SharedTextRunPreparer.prepare(projection, mathRequest: mathRequest, request: request,
                                                 token: token, owner: math.metrics.ownerIdentity) { face, text in
            guard let shaper = faces[face] else { throw ContractError.invalid("Missing selected text face") }
            return try shaper.shape(text)
        }
    }
    package func outline(resource: FontResource, size: DrawingPoints, glyph: GlyphID) throws -> [PathElement] {
        guard active else { throw ContractError.invalid("Inactive combined font owner") }
        if resource == math.metrics.identity.font { return try math.outline(resource: resource, size: size, glyph: glyph) }
        let request = try math.gate.activeRequest()
        let allowed = try [MathStyle.text, .script, .scriptScript].map { try math.metrics.size(for: $0, nominal: request.nominalSize) }
        guard allowed.contains(size) else { throw ContractError.invalid("Text font size outside active style envelope") }
        for (face, owner) in faces where try face.resource() == resource { return try owner.outline(size: size, glyph: glyph) }
        throw ContractError.invalid("Unknown combined font identity")
    }
    package func finish() throws { try math.finish(); active = false }
    package func close() throws {
        var first: (any Error)?
        for owner in faces.values { do { try owner.close() } catch { if first == nil { first = error } } }
        do { try math.close() } catch { if first == nil { first = error } }
        active = false
        if let first { throw first }
    }
}
