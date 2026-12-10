import Foundation
import CoreText
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts

/// Exact single-font production owner. Fresh/default one request; a larger bounded
/// batch is explicit. No CTFont, notation, display-list or result cache.
package final class OpenTypeFontProvider: NativeFontAccess, MathResourcePreparing {
    package static let revision = "W17.C.opentype-provider.v1"
    package let metrics: PreparedOpenTypeMetrics
    package let requestGate: OpenTypeRequestGate
    package var closure: FontClosure { metrics.closure }
    package var creatingPhysicalThread: UInt64 { face.creatingPhysicalThread }
    package var profile: LayoutProfile { metrics.profile }
    package var providerRevision: String {
        switch profile {
        case .openTypeW24: "W24.C.opentype-provider.everyday.v1"
        default: OpenTypeW26DotlessContract.providerProducer
        }
    }
    private let face: OpenTypeNativeFace
    private var performing = false

    package init(data: Data, identity: OpenTypeMathResourceIdentity, profile: LayoutProfile, maximumRequests: Int = 1,
                limits: OpenTypeDecodeLimits = .init(), physicalRoleData: Data? = nil, decorationRoleData: Data? = nil) throws {
        _ = try OpenTypeMathContract.layoutPolicy(for:profile)
        let selected = try OpenTypeMathResourceIdentity.selected(for: profile, face: identity.face)
        // The structural W26 envelope (W25V5, brace labels, macros) carries physical roles; W24 does not.
        let isStructural = profile != .openTypeW24
        guard identity == selected, (1...16_384).contains(maximumRequests),
              isStructural == (physicalRoleData != nil), isStructural == (decorationRoleData != nil) else {
            throw ContractError.invalid("Unadmitted OpenType resource/batch")
        }
        let native = try OpenTypeNativeFace(bytes:data,resource:identity.font,mathSHA256:identity.mathSHA256,limits:limits)
        do {
            let accentRoles: OpenTypeAccentRoleInventory?
            if let physicalRoleData {
                let sfnt = try OpenTypeSFNT(bytes:Array(data))
                accentRoles = try .init(data:native.data,gsubTable:sfnt.table("GSUB"),rolesData:physicalRoleData)
            } else { accentRoles = nil }
            let decorationRoles = try decorationRoleData.map { try OpenTypeDecorationRoleInventory(data:native.data,rolesData:$0) }
            var glyphs: [UInt32: OpenTypeGlyphMeasurement] = [:]
            var physical: [GlyphID: OpenTypeGlyphMeasurement] = [:]
            let physicalGlyphs: [GlyphID]
            let scalars: [OpenTypeW23FontInventory.Scalar]
            if isStructural {
                let inventory = try OpenTypeW25FontInventory(data:native.data,profile:.openTypeW25V5)
                physicalGlyphs = Set(inventory.physicalGlyphs+(accentRoles?.physicalGlyphs ?? [])+(decorationRoles?.physicalGlyphs ?? []))
                    .sorted { $0.rawValue < $1.rawValue }
                scalars = inventory.scalars
            } else {
                let inventory = try OpenTypeW24FontInventory(data:native.data)
                physicalGlyphs = inventory.physicalGlyphs; scalars = inventory.scalars
            }
            let batch = try native.measureBatch(physicalGlyphs)
            physical = Dictionary(uniqueKeysWithValues:batch.measurements.map { ($0.glyph,$0) })
            for record in scalars {
                if let id = record.glyph {
                    guard let measurement = physical[id] else { throw ContractError.invalid("Missing batch observation") }
                    glyphs[record.logicalScalar] = measurement
                }
            }
            let resources = try FontClosure(resolution:.openTypeMath(identity),fonts:[identity.font],stage:.observed)
            metrics = try .init(identity:identity,closure:resources,data:native.data,ownerIdentity:native.ownerIdentity,
                                glyphs:glyphs,profile:profile,physicalGlyphs:physical,accentRoles:accentRoles,decorationRoles:decorationRoles)
            requestGate = try .init(closure:resources,ownerIdentity:native.ownerIdentity,maximumRequests:maximumRequests,profile:profile,assertContext:{ try native.checkThread() })
            face = native
        } catch {
            try native.close(); throw error
        }
    }

    package static func withOwner<Value: Sendable>(data: Data, identity: OpenTypeMathResourceIdentity,
        profile: LayoutProfile, maximumRequests: Int = 1, limits: OpenTypeDecodeLimits = .init(),
        physicalRoleData: Data? = nil, decorationRoleData: Data? = nil, body: (OpenTypeFontProvider) throws -> Value) throws -> Value {
        let owner = try Self(data:data,identity:identity,profile:profile,maximumRequests:maximumRequests,limits:limits,
            physicalRoleData:physicalRoleData,decorationRoleData:decorationRoleData)
        do { let result = try body(owner); try owner.close(); return result }
        catch { try owner.close(); throw error }
    }

    package func perform<Value: Sendable>(token: RequestToken, request: LayoutRequest,
        body: (OpenTypeFontProvider) throws -> Value) throws -> Value {
        // Check before changing the current request, including a caught reentry.
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Reentrant OpenType perform") }
        do {
            try requestGate.begin(token:token,request:request)
            performing = true
            let value = try body(self)
            try requestGate.end(); performing = false
            return value
        } catch {
            performing = false
            try invalidate(); throw error
        }
    }

    /// Explicit live macro operation; the selected profile, owner, token and thread remain checked.
    package func performMacro<Value: Sendable>(token: RequestToken, compilation: AuthenticatedMacroCompilation,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        try performNotation(token: token, notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                            nominalSize: nominalSize, overflow: overflow, body: body)
    }

    package func performNotation<Value: Sendable>(token: RequestToken, notation: ValidatedNotationDocument, profile selected: LayoutProfile,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        guard profile == selected else { throw ContractError.invalid("Operation requires its explicit OpenType profile") }
        let request = try LayoutRequest(notation: notation, profile: selected,
                                        nominalSize: nominalSize, resources: closure, overflow: overflow)
        return try perform(token: token, request: request) { current in try body(current, request) }
    }

    /// A separately authenticated text operation uses the same thread, token,
    /// resource and close discipline without opening the old source gate.
    package func performText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Reentrant OpenType text perform") }
        let request = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                        nominalSize: nominalSize, resources: closure, overflow: overflow)
        do {
            try requestGate.beginText(token: token, request: request, compilation: compilation)
            performing = true
            let value = try body(self, request)
            try requestGate.end(); performing = false
            return value
        } catch {
            performing = false
            try invalidate(); throw error
        }
    }

    /// Explicit V3 source route; the historical text gate is unchanged.
    package func performAccentText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Reentrant OpenType accent perform") }
        let request = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                        nominalSize: nominalSize, resources: closure, overflow: overflow)
        do {
            try requestGate.beginAccentText(token: token, request: request, compilation: compilation)
            performing = true
            let value = try body(self, request)
            try requestGate.end(); performing = false
            return value
        } catch {
            performing = false
            try invalidate(); throw error
        }
    }

    /// Explicit V4 Unicode source operation.
    package func performExpandedText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Reentrant OpenType expanded perform") }
        let request = try LayoutRequest(notation: compilation.notation, profile: .openTypeW24,
                                        nominalSize: nominalSize, resources: closure, overflow: overflow)
        do {
            try requestGate.beginExpandedText(token: token, request: request, compilation: compilation)
            performing = true
            let value = try body(self, request)
            try requestGate.end(); performing = false
            return value
        } catch {
            performing = false
            try invalidate(); throw error
        }
    }

    /// Observe the separately selected finite plain-text repertoire from this
    /// exact STIX owner. No system fallback, replacement glyph or shaping is
    /// inferred from scalar membership.
    package func prepareText() throws -> PreparedOpenTypeText { try prepareText(unicodeSelection: false) }


    private func prepareText(unicodeSelection: Bool) throws -> PreparedOpenTypeText {
        try face.checkThread()
        guard !performing, profile == .openTypeW24, metrics.identity == (try OpenTypeMathResourceIdentity.w24(metrics.identity.face)) else {
            throw ContractError.invalid("Text resources require the exact W24 STIX owner")
        }
        var selected: [UInt32: GlyphID] = [:], missing = Set<UInt32>()
        let repertoire = unicodeSelection ? TextOpenTypeUnicodeResourcePolicy.textScalars : TextOpenTypeResourcePolicy.textScalars
        for scalar in repertoire.sorted() {
            do { selected[scalar] = try face.data.glyph(for: scalar) }
            catch OpenTypeDecodeFailure.missing(_) { missing.insert(scalar) }
        }
        let ids = Set(selected.values).sorted { $0.rawValue < $1.rawValue }
        let observations = try face.measureBatch(ids).measurements
        let byID = Dictionary(uniqueKeysWithValues: observations.map { ($0.glyph, $0) })
        var glyphs: [UInt32: OpenTypeGlyphMeasurement] = [:]
        for (scalar, id) in selected {
            guard let measurement = byID[id] else { throw ContractError.invalid("Missing measured text glyph") }
            glyphs[scalar] = measurement
        }
        return try .init(metrics: metrics, glyphs: glyphs, missing: missing, unicodeSelection: unicodeSelection)
    }

    package func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
        let active = try requestGate.activeRequest()
        do {
            guard request.profile == active.profile, request.resources == active.resources else {
                throw ContractError.invalid("OpenType preparation differs from current request")
            }
            return .prepared(try .init(request:request,providerRevision:providerRevision))
        } catch {
            try invalidate(); throw error
        }
    }

    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        let request = try requestGate.activeRequest()
        do {
            guard id == metrics.identity.font.id else { throw ContractError.invalid("Unknown current OpenType font") }
            let allowed = try [MathStyle.text,.script,.scriptScript].map { try metrics.size(for:$0,nominal:request.nominalSize) }
            guard allowed.contains(pointSize) else { throw ContractError.invalid("Font size outside exact current OpenType style envelope") }
            return try face.withFont(pointSize:pointSize,providerRevision:providerRevision,body:body)
        } catch {
            try invalidate(); throw error
        }
    }

    package func close() throws {
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Cannot close active OpenType perform") }
        try requestGate.close(); try face.close()
    }

    private func invalidate() throws {
        try requestGate.invalidate(); try face.close()
    }
}
