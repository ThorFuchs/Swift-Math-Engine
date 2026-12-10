import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathCatalog
import RhoeMathNotation
import RhoeMathOpenTypeResources

/// Owns the existing math provider and four verified text faces for one request.
package final class FreeTypeOpenTypeTextOwner {
    package let math: FreeTypeOpenTypeOwner
    package let closure: FontClosure
    private let faces: [OpenTypeTextFace: HarfBuzzTextFace]
    private let digitFonts: FreeTypeKaTeXOwner?
    private var active = false

    package init(profile: LayoutProfile, size: DrawingPoints, registry: RegistrySnapshot, needsDigits: Bool,
                 custom: CustomOpenTypeMathFont? = nil, customMathData: Data? = nil,
                 customTextData: [OpenTypeTextFace: Data] = [:]) throws {
        if custom != nil && needsDigits { throw OpenTypeProjectionFailure(code: .unsupportedFeature, message: "Custom styled-digit faces are not yet supported") }
        let math = try FreeTypeOpenTypeOwner(profile: profile, custom: custom, bytes: customMathData)
        do {
            var faces: [OpenTypeTextFace: HarfBuzzTextFace] = [:]
            let selectedFaces = custom == nil ? OpenTypeTextFace.sharedFaces : OpenTypeTextFace.stixFaces
            for face in selectedFaces {
                let bytes: Data
                if custom != nil {
                    guard let supplied = customTextData[face] else { throw SharedTextShapingFailure("Selected supplementary text face was not supplied") }
                    bytes = supplied
                } else { bytes = try OpenTypeMathResources.textData(face) }
                faces[face] = try HarfBuzzTextFace(bytes: bytes, face: face, size: size)
            }
            let digitFonts = try needsDigits ? FreeTypeKaTeXOwner(registry: registry) : nil
            let digits = try needsDigits ? StyledDigitContract.resources() : []
            if let digitFonts, !digits.allSatisfy({ digitFonts.closure.fonts.contains($0) }) {
                try? digitFonts.close(); throw ContractError.invalid("Styled-digit provider identity mismatch")
            }
            let fonts = try Array(Set([math.metrics.identity.font] + selectedFaces.map { try $0.resource() } + digits))
            let resolution: ResourceResolution = custom == nil ? .openTypeSharedTextFamilies(math.metrics.identity, styledDigits: needsDigits)
                : .openTypeSharedMathText(math.metrics.identity)
            let closure = try FontClosure(resolution: resolution, fonts: fonts, stage: .observed)
            self.math = math; self.faces = faces; self.closure = closure; self.digitFonts = digitFonts
        } catch { try? math.close(); throw error }
    }

    package func prepare(_ projection: SharedOpenTypeTextProjection, size: DrawingPoints, token: RequestToken, equationWidth: DrawingPoints? = nil) throws -> PreparedOpenTypeSharedText {
        let compilation = projection.compilation
        let mathRequest = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                            nominalSize: size, resources: math.closure, overflow: .unbounded, equationWidth: equationWidth)
        try math.begin(mathRequest, token: token); active = true
        let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                        nominalSize: size, resources: closure, overflow: .unbounded, equationWidth: equationWidth)
        return try SharedTextRunPreparer.prepare(projection, mathRequest: mathRequest, request: request,
                                                 token: token, owner: math.metrics.ownerIdentity, styledDigit: { node, recipe in
            guard let digitFonts = self.digitFonts else { throw ContractError.invalid("Missing styled-digit font owner") }
            return try StyledDigitPreparation.prepare(node: node, recipe: recipe, metrics: digitFonts.metrics, size: size)
        }, mathSymbol: { node in
            try SharedTextMathSymbol.prepare(node, metrics: self.math.metrics, size: size)
        }) { face, text in
            guard let shaper = faces[face] else { throw SharedTextShapingFailure("Selected supplementary text face was not supplied") }
            return try shaper.shape(text)
        }
    }
    package func outline(resource: FontResource, size: DrawingPoints, glyph: GlyphID) throws -> [PathElement] {
        guard active else { throw ContractError.invalid("Inactive combined font owner") }
        if resource == math.metrics.identity.font { return try math.outline(resource: resource, size: size, glyph: glyph) }
        let request = try math.gate.activeRequest()
        let allowed = try [MathStyle.text, .script, .scriptScript].map { try math.metrics.size(for: $0, nominal: request.nominalSize) }
        guard allowed.contains(size) else { throw ContractError.invalid("Text font size outside active style envelope") }
        if let digitFonts, try StyledDigitContract.resources().contains(resource) {
            return try digitFonts.face(for: resource.id).observe(glyph: glyph, pointSize: size).path
        }
        for (face, owner) in faces where try face.resource() == resource { return try owner.outline(size: size, glyph: glyph) }
        throw ContractError.invalid("Unknown combined font identity")
    }
    package func finish() throws { try math.finish(); active = false }
    package func close() throws {
        var first: (any Error)?
        for owner in faces.values { do { try owner.close() } catch { if first == nil { first = error } } }
        do { try digitFonts?.close() } catch { if first == nil { first = error } }
        do { try math.close() } catch { if first == nil { first = error } }
        active = false
        if let first { throw first }
    }
}
