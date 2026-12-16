import Foundation
import CoreText
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts

/// A new combined resource owner around the unchanged math request gate.
/// The initial physical selection is one same-style text-only source run.
package final class OpenTypeMathTextOwner: NativeFontAccess {
    package let math: OpenTypeFontProvider
    package let closure: FontClosure
    private let thread: pthread_t
    private let shapers: [OpenTypeTextFace: OpenTypeStyledTextShaper]
    private let mathFace: OpenTypeMathFace
    private let size: DrawingPoints
    private var active: LayoutRequest?
    private var activeMath: LayoutRequest?
    private var activeToken: RequestToken?
    private var expandedFonts = false
    private var closed = false

    /// Explicit combined owner for the shared macro source and pinned roles.
    package convenience init(sharedMathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                            physicalRoleData: Data, decorationRoleData: Data,
                            sharedProfile: LayoutProfile = .openTypeSharedText, face: OpenTypeMathFace = .stixTwo) throws {
        guard (sharedProfile == .openTypeSharedText) else { throw ContractError.invalid("Unselected shared math/text profile") }
        try self.init(mathData: sharedMathData, textData: textData, nominalSize: nominalSize,
                      profile: sharedProfile, physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData, face: face)
    }

    private init(mathData: Data, textData: [OpenTypeTextFace: Data], nominalSize: DrawingPoints,
                 profile: LayoutProfile, physicalRoleData: Data?, decorationRoleData: Data?, face mathFace: OpenTypeMathFace) throws {
        guard Set(textData.keys) == Set(mathFace.textFaces), nominalSize.value > 0 else {
            throw ContractError.invalid("Combined owner requires the math face's exact text faces and a positive size")
        }
        self.mathFace = mathFace
        let identity: OpenTypeMathResourceIdentity = try .packaged(mathFace)
        let mathOwner = try OpenTypeFontProvider(data: mathData, identity: identity, profile: profile,
                                                physicalRoleData: physicalRoleData, decorationRoleData: decorationRoleData)
        do {
            var selected: [OpenTypeTextFace: OpenTypeStyledTextShaper] = [:]
            for face in mathFace.textFaces {
                guard let data = textData[face] else { throw ContractError.invalid("Missing text face \(face)") }
                selected[face] = try OpenTypeStyledTextShaper(data: data, face: face, pointSize: nominalSize.value)
            }
            closure = try FontClosure(resolution: .openTypeSharedMathText(identity),
                fonts: [identity.font] + mathFace.textFaces.map { try $0.resource() }, stage: .observed)
            math = mathOwner; shapers = selected; size = nominalSize; thread = pthread_self()
        } catch { try? mathOwner.close(); throw error }
    }

    package func performShared<Value: Sendable>(token: RequestToken, notation: ValidatedNotationDocument, profile: LayoutProfile,
        body: (OpenTypeMathTextOwner, LayoutRequest) throws -> Value) throws -> Value {
        guard pthread_equal(thread, pthread_self()) != 0,
              !closed, active == nil, math.profile == profile else {
            throw ContractError.invalid("Shared combined owner requires its current source and physical thread")
        }
        return try math.performNotation(token: token, notation: notation, profile: profile, nominalSize: size) { _, mathRequest in
            let combined = try LayoutRequest(notation: notation, profile: profile,
                                             nominalSize: size, resources: closure)
            active = combined; activeMath = mathRequest; activeToken = token
            defer { active = nil; activeMath = nil; activeToken = nil; expandedFonts = false }
            return try body(self, combined)
        }
    }

    package func prepareShared(_ projection: SharedOpenTypeTextProjection,
                               fallback: SystemTextFallback? = nil) throws -> PreparedOpenTypeSharedText {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, let request = active,
              let mathRequest = activeMath, let token = activeToken,
              (math.profile == .openTypeSharedText),
              projection.profile == math.profile, projection.notation == request.notation else {
            throw ContractError.invalid("Shared shaping requires its current authenticated source and owner")
        }
        try math.requestGate.validate(mathRequest, token: token)
        let prepared = try SharedTextRunPreparer.prepare(projection, request: request, mathRequest: mathRequest, token: token,
            math: math.metrics, mathFace: mathFace, size: size, fallback: fallback) { face, text in
            guard let shaper = shapers[face] else { throw ContractError.invalid("Missing selected shared text face") }
            return try shaper.shapeShared(text)
        }
        expandedFonts = true
        return prepared
    }

    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active != nil, let current = activeMath else {
            throw ContractError.invalid("Native combined font access requires an active request")
        }
        try math.requestGate.validate(current)
        if id == math.metrics.identity.font.id { return try math.withVerifiedFont(id, pointSize: pointSize, body: body) }
        for (face, owner) in shapers where try face.resource().id == id {
            if pointSize == size { return try owner.withVerifiedFont(pointSize: pointSize, body: body) }
            // Script styles and the sizing commands (\tiny to \Huge).
            let allowed = try math.metrics.sizeEnvelope(nominal: size)
            guard expandedFonts, allowed.contains(pointSize) else { throw ContractError.invalid("Unselected scaled text font") }
            return try owner.withScaledFont(pointSize: pointSize, body: body)
        }
        throw ContractError.invalid("Unknown combined font")
    }

    package func close() throws {
        guard pthread_equal(thread, pthread_self()) != 0, !closed, active == nil else {
            throw ContractError.invalid("Invalid combined owner close")
        }
        for shaper in shapers.values { try shaper.close() }
        try math.close(); closed = true
    }
}
