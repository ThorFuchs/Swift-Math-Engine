import Foundation
import CoreText
import RhoeMathModel
import RhoeMathFontData
import RhoeMathNativeContracts

/// Exact single-font production owner. Fresh/default one request; a larger bounded
/// batch is explicit. No CTFont, notation, display-list or result cache.
public final class OpenTypeFontProvider: NativeFontAccess, MathResourcePreparing {
    public static let revision = "W17.C.opentype-provider.v1"
    public let metrics: PreparedOpenTypeMetrics
    public let requestGate: OpenTypeRequestGate
    public var closure: FontClosure { metrics.closure }
    public var creatingPhysicalThread: UInt64 { face.creatingPhysicalThread }
    public var profile: LayoutProfile { metrics.profile }
    public var providerRevision: String {
        switch profile {
        case .openTypeO1: Self.revision
        case .openTypeO3: "W19.C.opentype-provider.v3"
        case .openTypeW23: "W23.C.opentype-provider.common.v1"
        case .openTypeW24: "W24.C.opentype-provider.everyday.v1"
        case .openTypeMacroSymbolsV1: "RC1.S2.C.opentype-provider.macro.symbols.v1"
        case .openTypeMacroScriptsV1: "RC1.S2.C.opentype-provider.macro.symbols-scripts.v1"
        case .openTypeMacroStructuresV1: "RC1.S2.C.opentype-provider.macro.structures.v1"
        case .openTypeMacroStructuresV2: "RC1.S2.C.opentype-provider.macro.structures.v2"
        case .openTypeMacroDefinitionsV1: "RC1.S2.C.opentype-provider.macro.definitions.v1"
        case .openTypeMacroDefinitionsV2: "RC1.S2.C.opentype-provider.macro.definitions.v2"
        case .openTypeMacroBuiltinsV1: "RC1.S2.C.opentype-provider.macro.builtins.v1"
        case .openTypeW25: OpenTypeW25Contract.providerProducer
        case .openTypeW25V2: OpenTypeW26Contract.providerProducer
        case .openTypeW25V3: OpenTypeW26AccentContract.providerProducer
        case .openTypeW25V4: OpenTypeW26DecorationContract.providerProducer
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1, .openTypeMacroSharedV1, .openTypeMacroSharedV2, .openTypeMacroSharedV3, .openTypeMacroSharedV4, .openTypeMacroSharedV5, .openTypeMacroSharedV6, .openTypeMacroSharedV7, .openTypeMacroSharedV8, .openTypeMacroSharedV9, .openTypeMacroSharedV10, .openTypeMacroSharedV11, .openTypeMacroSharedV12, .openTypeMacroSharedV13, .openTypeMacroSharedV15, .openTypeMacroSharedV14: OpenTypeW26DotlessContract.providerProducer
        default: "W18.C.opentype-provider.v2"
        }
    }
    private let face: OpenTypeNativeFace
    private var performing = false

    public init(data: Data, identity: OpenTypeMathResourceIdentity, profile: LayoutProfile = .openTypeO1, maximumRequests: Int = 1,
                limits: OpenTypeDecodeLimits = .init(), physicalRoleData: Data? = nil, decorationRoleData: Data? = nil) throws {
        _ = try OpenTypeMathContract.layoutPolicy(for:profile)
        let selected: OpenTypeMathResourceIdentity
        if (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) { selected = try OpenTypeW26DotlessContract.resources }
        else if profile == .openTypeW25V4 { selected = try OpenTypeW26DecorationContract.resources }
        else if profile == .openTypeW25V3 { selected = try OpenTypeW26AccentContract.resources }
        else if profile == .openTypeW25V2 { selected = try OpenTypeW26Contract.resources }
        else if profile == .openTypeW25 { selected = try .stixW25() }
        else if (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) { selected = try .stixW24() }
        else if profile == .openTypeW23 { selected = try .stixW23() }
        else { selected = try profile == .openTypeO3 ? .stixO3() : .stixO1() }
        let custom = identity.isCustom && profile == .openTypeMacroSharedV15
        guard (identity == selected || custom), (1...16_384).contains(maximumRequests),
              (custom ? physicalRoleData == nil : (profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)))))))))))))))) == (physicalRoleData != nil)),
              (custom ? decorationRoleData == nil : (profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15)))))))))))))))) == (decorationRoleData != nil)) else {
            throw ContractError.invalid("Unadmitted OpenType resource/batch")
        }
        let native = try OpenTypeNativeFace(bytes:data,resource:identity.font,mathSHA256:identity.mathSHA256,limits:limits)
        do {
            let accentRoles: OpenTypeAccentRoleInventory?
            if let physicalRoleData {
                let sfnt = try OpenTypeSFNT(bytes:Array(data))
                accentRoles = try .init(data:native.data,gsubTable:sfnt.table("GSUB"),rolesData:physicalRoleData)
            } else if custom {
                let sfnt = try OpenTypeSFNT(bytes: Array(data))
                accentRoles = try? OpenTypeAccentRoleInventory(customData: native.data, gsubTable: sfnt.table("GSUB"))
            } else { accentRoles = nil }
            let decorationRoles = try custom ? OpenTypeDecorationRoleInventory(customData: native.data)
                : decorationRoleData.map { try OpenTypeDecorationRoleInventory(data:native.data,rolesData:$0) }
            var glyphs: [UInt32: OpenTypeGlyphMeasurement] = [:]
            var physical: [GlyphID: OpenTypeGlyphMeasurement] = [:]
            if profile == .openTypeW23 || (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) || profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
                let physicalGlyphs: [GlyphID]
                let scalars: [OpenTypeW23FontInventory.Scalar]
                if profile == .openTypeW25 || profile == .openTypeW25V2 || profile == .openTypeW25V3 || profile == .openTypeW25V4 || (profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) {
                    let inventory = try OpenTypeW25FontInventory(data:native.data,profile:(profile == .openTypeW25V5 || (profile == .openTypeRC1BraceLabelsV1 || (profile == .openTypeMacroSharedV1 || profile == .openTypeMacroSharedV2 || (profile == .openTypeMacroSharedV3 || (profile == .openTypeMacroSharedV4 || (profile == .openTypeMacroSharedV5 || (profile == .openTypeMacroSharedV6 || (profile == .openTypeMacroSharedV7 || (profile == .openTypeMacroSharedV8 || (profile == .openTypeMacroSharedV9 || (profile == .openTypeMacroSharedV10 || (profile == .openTypeMacroSharedV11 || (profile == .openTypeMacroSharedV12 || (profile == .openTypeMacroSharedV13 || (profile == .openTypeMacroSharedV14 || profile == .openTypeMacroSharedV15))))))))))))))) ? .openTypeW25V5:.openTypeW25, custom: custom)
                    physicalGlyphs = Set(inventory.physicalGlyphs+(accentRoles?.physicalGlyphs ?? [])+(decorationRoles?.physicalGlyphs ?? [])).sorted { $0.rawValue < $1.rawValue }
                    scalars = inventory.scalars
                } else if (profile == .openTypeW24 || profile == .openTypeMacroSymbolsV1 || profile == .openTypeMacroScriptsV1 || profile == .openTypeMacroStructuresV1 || (profile == .openTypeMacroStructuresV2 || (profile == .openTypeMacroDefinitionsV1 || (profile == .openTypeMacroDefinitionsV2 || profile == .openTypeMacroBuiltinsV1)))) {
                    let inventory = try OpenTypeW24FontInventory(data:native.data)
                    physicalGlyphs = inventory.physicalGlyphs; scalars = inventory.scalars
                } else {
                    let inventory = try OpenTypeW23FontInventory(data:native.data)
                    physicalGlyphs = inventory.physicalGlyphs; scalars = inventory.scalars
                }
                let batch = try native.measureBatch(physicalGlyphs)
                physical = Dictionary(uniqueKeysWithValues:batch.measurements.map { ($0.glyph,$0) })
                for record in scalars {
                    if let id = record.glyph {
                        guard let measurement = physical[id] else { throw ContractError.invalid("Missing W23 batch observation") }
                        glyphs[record.logicalScalar] = measurement
                    }
                }
            } else {
            // Fixed admitted69 scalar set; no request-driven unbounded glyph prefetch.
            guard OpenTypeMathContract.semanticScalars.count == 69 else { throw ContractError.invalid("Changed O1 semantic preparation scope") }
            for scalar in OpenTypeMathContract.semanticScalars.sorted() {
                glyphs[scalar] = try native.measure(native.data.glyph(for:scalar))
            }
            if profile == .openTypeO3 {
                for value in glyphs.values { physical[value.glyph] = value }
                let inventory = try OpenTypeConstructionInventory(data: native.data)
                for glyph in inventory.glyphs where physical[glyph] == nil {
                    physical[glyph] = try native.measure(glyph)
                }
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

    public static func withOwner<Value: Sendable>(data: Data, identity: OpenTypeMathResourceIdentity,
        profile: LayoutProfile = .openTypeO1, maximumRequests: Int = 1, limits: OpenTypeDecodeLimits = .init(),
        physicalRoleData: Data? = nil, decorationRoleData: Data? = nil, body: (OpenTypeFontProvider) throws -> Value) throws -> Value {
        let owner = try Self(data:data,identity:identity,profile:profile,maximumRequests:maximumRequests,limits:limits,
            physicalRoleData:physicalRoleData,decorationRoleData:decorationRoleData)
        do { let result = try body(owner); try owner.close(); return result }
        catch { try owner.close(); throw error }
    }

    public func perform<Value: Sendable>(token: RequestToken, request: LayoutRequest,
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
    public func performMacro<Value: Sendable>(token: RequestToken, compilation: AuthenticatedMacroCompilation,
        nominalSize: DrawingPoints, overflow: OverflowPolicy = .unbounded, equationWidth: DrawingPoints? = nil,
        body: (OpenTypeFontProvider, LayoutRequest) throws -> Value) throws -> Value {
        guard profile == compilation.request.selection.openTypeProfile else { throw ContractError.invalid("Macro operation requires its explicit OpenType profile") }
        let request = try LayoutRequest(notation: compilation.notation, profile: compilation.request.selection.openTypeProfile,
                                        nominalSize: nominalSize, resources: closure, overflow: overflow, equationWidth: equationWidth)
        return try perform(token: token, request: request) { current in try body(current, request) }
    }

    /// A separately authenticated text operation uses the same thread, token,
    /// resource and close discipline without opening the old source gate.
    public func performText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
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
    public func performAccentText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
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
    public func performExpandedText<Value: Sendable>(token: RequestToken, compilation: AuthenticatedTextCompilation,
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
    public func prepareText() throws -> PreparedOpenTypeText { try prepareText(unicodeSelection: false) }

    public func prepareUnicodeText() throws -> PreparedOpenTypeText { try prepareText(unicodeSelection: true) }

    private func prepareText(unicodeSelection: Bool) throws -> PreparedOpenTypeText {
        try face.checkThread()
        guard !performing, profile == .openTypeW24, metrics.identity == (try OpenTypeMathResourceIdentity.stixW24()) else {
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

    public func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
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

    public func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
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

    public func close() throws {
        try face.checkThread()
        guard !performing else { throw ContractError.invalid("Cannot close active OpenType perform") }
        try requestGate.close(); try face.close()
    }

    private func invalidate() throws {
        try requestGate.invalidate(); try face.close()
    }
}
