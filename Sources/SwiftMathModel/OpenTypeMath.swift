import Foundation

/// Percentage values never enter design-unit conversion. Script levels apply
/// their own percentage to nominal text size, rather than multiplying levels.
package struct MathPercentage: Codable, Hashable, Sendable {
    package let value: UInt16
    package init(_ value: UInt16) throws {
        guard value <= 100 else { throw ContractError.invalid("Invalid finite MATH percentage") }
        self.value = value
    }
    package init(from decoder: any Decoder) throws { try self.init(decoder.singleValueContainer().decode(UInt16.self)) }
    package func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
    package func applying(toNominal size: DrawingPoints) throws -> DrawingPoints {
        guard size.value > 0, value > 0 else { throw ContractError.invalid("Nonpositive script size") }
        return try DrawingPoints(size.value * Double(value) / 100)
    }
}

package enum OpenTypeMathContract {
    package static let decoderRevision = "W17.C.opentype-decoder.v1"
    package static let metricsRevision = "W17.C.opentype-metrics.v1"
    package static let layoutPolicy = "W17.C.opentype-scripts.v1"
    package static let devicePolicy = "W17.design-units-no-device.v1"
    /// Finite structural capability, separate from unchanged font/map identities.
    package static func projectionProducer(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeW24: W24Contract.openTypeProjectionProducer
        case .openTypeMacroSharedV15: "RC1.S2.B.opentype.macro.shared.v15"
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1: OpenTypeW26DotlessContract.projectionProducer
        default: throw ContractError.invalid("Unadmitted OpenType projection profile")
        }
    }
    package static func metricsRevision(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeW24: OpenTypeW24Contract.metricsRevision
        case .openTypeW25V5, .openTypeRC1BraceLabelsV1, .openTypeMacroSharedV15: OpenTypeW26DotlessContract.metricsRevision
        default: throw ContractError.invalid("Unadmitted OpenType metrics profile")
        }
    }
    package static func layoutPolicy(for profile: LayoutProfile) throws -> String {
        switch profile {
        case .openTypeW24: OpenTypeW24Contract.layoutPolicy
        case .openTypeW25V5: OpenTypeW26DotlessContract.layoutPolicy
        case .openTypeRC1BraceLabelsV1: "RC1.C.opentype.brace-labels.v1"
        case .openTypeMacroSharedV15: "RC1.S2.C.opentype.macro.shared.v15"
        default: throw ContractError.invalid("Unadmitted OpenType layout profile")
        }
    }
    package static let fontSHA256 = "3a5f3f26f40d5698b3c62dd085d48d6663696a3f80825aab8b553d5097518e8c"
    package static let mathSHA256 = "0af4bf095e9d3a968b460b83d589b5c0a6dc58762fe1f3cb3dece03fd5344c4a"
    package static let manifestSHA256 = "62ff1a3f63b196ee0b2e55e75aab86a4120325170e85f044c4ac713d058630b8"
    package static func semanticMapIdentity(for profile: LayoutProfile) throws -> RegistryIdentity {
        _ = try projectionProducer(for: profile)
        if profile == .openTypeW24 { return try OpenTypeW24Contract.logicalMapIdentity }
        return try OpenTypeW26DotlessContract.logicalMapIdentity
    }
    /// Logical delimiter meanings stay separate from physical construction lookup.
    package static let delimiterSemanticScalars: Set<UInt32> = [40, 41, 91, 93, 123, 125, 8739, 8741, 8968, 8969, 8970, 8971, 10216, 10217]
    package static func delimiterConstructionScalar(for logicalScalar: UInt32) throws -> UInt32 {
        guard delimiterSemanticScalars.contains(logicalScalar) else { throw ContractError.invalid("Unselected O3 delimiter meaning") }
        switch logicalScalar {
        case 0x2223: return 0x007C
        case 0x2225: return 0x2016
        default: return logicalScalar
        }
    }
    package static func stixFont() throws -> FontResource {
        try FontResource(id: FontID(rawValue: "stix-two-math/2.13b171/regular"), binarySHA256: SHA256Digest(fontSHA256),
            faceIndex: 0, postScriptName: "STIXTwoMath-Regular", glyphCount: 6760, unitsPerEm: 1000)
    }
    package static func points(_ length: FontDesignUnits, pointSize: DrawingPoints, unitsPerEm: UInt16) throws -> DrawingPoints {
        guard pointSize.value > 0, (16...16_384).contains(unitsPerEm) else { throw ContractError.invalid("Invalid MATH scale") }
        return try DrawingPoints(length.value * pointSize.value / Double(unitsPerEm))
    }
}

/// A production selection descriptor, not a trusted font-data snapshot. C must
/// derive trusted tables/handles from these exact bytes and verify the envelope.
package struct OpenTypeMathResourceIdentity: Codable, Hashable, Sendable {
    package let revision: String
    package let font: FontResource
    package let mathSHA256: SHA256Digest
    package let manifestSHA256: SHA256Digest
    package let decoderRevision: String
    package let devicePolicy: String
    package let semanticMap: RegistryIdentity
    package init(revision: String, font: FontResource, mathSHA256: SHA256Digest, manifestSHA256: SHA256Digest,
                decoderRevision: String, devicePolicy: String, semanticMap: RegistryIdentity) throws {
        let w24Map = try OpenTypeW24Contract.logicalMapIdentity
        let w24Selection = revision == OpenTypeW24Contract.resourceRevision
            && manifestSHA256.hex == OpenTypeW24Contract.manifestSHA256
            && semanticMap == w24Map
        let w25Map = try OpenTypeW25Contract.logicalMapIdentity
        let w25Selection = revision == OpenTypeW25Contract.resourceRevision
            && manifestSHA256.hex == OpenTypeW25Contract.manifestSHA256
            && semanticMap == w25Map
        let accentSelection = revision == OpenTypeW26AccentContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26AccentContract.manifestSHA256
            && semanticMap == w25Map
        let decorationSelection = revision == OpenTypeW26DecorationContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26DecorationContract.manifestSHA256
            && semanticMap == w25Map
        let dotlessMap = try OpenTypeW26DotlessContract.logicalMapIdentity
        let dotlessSelection = revision == OpenTypeW26DotlessContract.resourceRevision
            && manifestSHA256.hex == OpenTypeW26DotlessContract.manifestSHA256
            && semanticMap == dotlessMap
        // Every admitted face, STIX Two Math included, is selected by its W24-W26
        // manifests (OpenTypeMathFace lists the other faces' manifests).
        let stix = w24Selection || w25Selection || accentSelection || decorationSelection || dotlessSelection
        let face = OpenTypeMathFace.of(font)
        var faceSelection = false
        if let face, face != .stixTwo {
            for selection in OpenTypeMathFace.Selection.allCases where revision == face.revision(selection)
                && manifestSHA256.hex == face.manifestSHA256(selection) {
                let map = try OpenTypeMathFace.logicalMap(selection)
                if semanticMap == map { faceSelection = true }
            }
        }
        guard let face, face == .stixTwo ? stix : faceSelection, mathSHA256.hex == face.mathSHA256,
              decoderRevision == OpenTypeMathContract.decoderRevision, devicePolicy == OpenTypeMathContract.devicePolicy else {
            throw ContractError.invalid("Unadmitted OpenType resource selection")
        }
        self.revision = revision; self.font = font; self.mathSHA256 = mathSHA256; self.manifestSHA256 = manifestSHA256
        self.decoderRevision = decoderRevision; self.devicePolicy = devicePolicy; self.semanticMap = semanticMap
    }
    package static func stixW24() throws -> Self {
        try Self(revision:OpenTypeW24Contract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW24Contract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW24Contract.logicalMapIdentity)
    }
    package static func stixW25() throws -> Self {
        try Self(revision:OpenTypeW25Contract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW25Contract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW25Contract.logicalMapIdentity)
    }
    package static func stixW26Accents() throws -> Self {
        try Self(revision:OpenTypeW26AccentContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26AccentContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26AccentContract.logicalMapIdentity)
    }
    package static func stixW26Decorations() throws -> Self {
        try Self(revision:OpenTypeW26DecorationContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26DecorationContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26DecorationContract.logicalMapIdentity)
    }
    package static func stixW26Dotless() throws -> Self {
        try Self(revision:OpenTypeW26DotlessContract.resourceRevision,font:OpenTypeMathContract.stixFont(),
            mathSHA256:SHA256Digest(OpenTypeMathContract.mathSHA256),manifestSHA256:SHA256Digest(OpenTypeW26DotlessContract.manifestSHA256),
            decoderRevision:OpenTypeMathContract.decoderRevision,devicePolicy:OpenTypeMathContract.devicePolicy,
            semanticMap:OpenTypeW26DotlessContract.logicalMapIdentity)
    }
    private enum CodingKeys: String, CodingKey { case revision, font, mathSHA256, manifestSHA256, decoderRevision, devicePolicy, semanticMap }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(revision: c.decode(String.self, forKey: .revision), font: c.decode(FontResource.self, forKey: .font),
            mathSHA256: c.decode(SHA256Digest.self, forKey: .mathSHA256), manifestSHA256: c.decode(SHA256Digest.self, forKey: .manifestSHA256),
            decoderRevision: c.decode(String.self, forKey: .decoderRevision), devicePolicy: c.decode(String.self, forKey: .devicePolicy),
            semanticMap: c.decode(RegistryIdentity.self, forKey: .semanticMap))
    }
}

package struct OpenTypeSemanticAtom: Codable, Hashable, Sendable {
    package let nodeID: NodeID
    package let scalars: [UInt32]
    package let atomClass: AtomClass
    package let variant: MathVariant
    /// The logical map of the profile that produced the atom: W24 or W26 dotless.
    package let selection: RegistryIdentity
    package init(nodeID: NodeID, scalars: [UInt32], atomClass: AtomClass, variant: MathVariant,
                selection: RegistryIdentity) throws {
        guard !scalars.isEmpty, scalars.count <= 16_384 else { throw ContractError.invalid("Empty or oversized semantic scalar payload") }
        let admitted: Set<UInt32>
        if selection == (try OpenTypeW26DotlessContract.logicalMapIdentity) {
            admitted = OpenTypeW26DotlessContract.logicalScalars
        } else if selection == (try OpenTypeW24Contract.logicalMapIdentity) {
            admitted = OpenTypeW24Contract.logicalScalars
        } else {
            throw ContractError.invalid("Unadmitted logical map selection")
        }
        guard scalars.allSatisfy({ admitted.contains($0) }) else {
            throw ContractError.invalid("Unselected logical scalar payload")
        }
        self.nodeID = nodeID; self.scalars = scalars; self.atomClass = atomClass; self.variant = variant
        self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case nodeID, scalars, atomClass, variant, selection }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(nodeID: c.decode(NodeID.self, forKey: .nodeID), scalars: c.decode([UInt32].self, forKey: .scalars),
            atomClass: c.decode(AtomClass.self, forKey: .atomClass), variant: c.decode(MathVariant.self, forKey: .variant),
            selection: c.decode(RegistryIdentity.self, forKey: .selection))
    }
}

/// A logical endpoint, never a prepared glyph or placement. Nil is checked
/// against the original null delimiter intent at the projection boundary.
package struct OpenTypeSemanticDelimiter: Codable, Hashable, Sendable {
    package let nodeID: NodeID
    package let logicalScalar: UInt32?
    package let intent: DelimiterIntent
    package let selection: RegistryIdentity
    package init(nodeID: NodeID, logicalScalar: UInt32?, intent: DelimiterIntent,
                selection: RegistryIdentity) throws {
        let ids: Set<String>, scalars: Set<UInt32>
        if selection == (try OpenTypeW26DotlessContract.logicalMapIdentity) {
            ids = OpenTypeW26DotlessContract.delimiterIDs; scalars = OpenTypeW26DotlessContract.logicalScalars
        } else if selection == (try OpenTypeW24Contract.logicalMapIdentity) {
            ids = OpenTypeW24Contract.delimiterIDs; scalars = OpenTypeW24Contract.logicalScalars
        } else {
            throw ContractError.invalid("Unadmitted logical map selection")
        }
        guard ids.contains(intent.definitionID), logicalScalar.map({ scalars.contains($0) }) ?? true else {
            throw ContractError.invalid("Unselected delimiter meaning")
        }
        guard let definition = intent.definition, definition.logicalText.unicodeScalars.count <= 1,
              logicalScalar == definition.logicalText.unicodeScalars.first?.value else {
            throw ContractError.invalid("Delimiter meaning differs from its intent")
        }
        self.nodeID = nodeID; self.logicalScalar = logicalScalar; self.intent = intent; self.selection = selection
    }
    private enum CodingKeys: String, CodingKey { case nodeID, logicalScalar, intent, selection }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(nodeID: c.decode(NodeID.self, forKey: .nodeID), logicalScalar: c.decodeIfPresent(UInt32.self, forKey: .logicalScalar),
            intent: c.decode(DelimiterIntent.self, forKey: .intent), selection: c.decode(RegistryIdentity.self, forKey: .selection))
    }
}

/// Portable metadata carrier. B owns finite semantic interpretation/preflight;
/// C must use B's reviewed validation before trusting user-supplied projections.
/// This does not change or replace the original notation tree or logical Core.
package struct OpenTypeSemanticProjection: Codable, Hashable, Sendable {
    package let document: ValidatedNotationDocument
    package let semanticMap: RegistryIdentity
    package let producer: String
    package let atoms: [OpenTypeSemanticAtom]
    package let profile: LayoutProfile
    package let delimiters: [OpenTypeSemanticDelimiter]
    package init(document: ValidatedNotationDocument, semanticMap: RegistryIdentity, producer: String, atoms: [OpenTypeSemanticAtom],
                profile: LayoutProfile, delimiters: [OpenTypeSemanticDelimiter] = []) throws {
        guard semanticMap == (try OpenTypeMathContract.semanticMapIdentity(for: profile)),
              producer == (try OpenTypeMathContract.projectionProducer(for: profile)) else {
            throw ContractError.invalid("Foreign OpenType semantic/source binding")
        }
        let macroSharedV15 = profile == .openTypeMacroSharedV15
        guard (document.schemaVersion == W24Contract.notationSchemaVersion && document.draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer))
                  || (macroSharedV15 && document.schemaVersion == MacroCompilationContract.latestNotationSchemaVersion && document.draft.producer == .compatibilityCompiler(revision: MacroCompilationContract.latestCompilerProducer)),
              document.draft.atomContractRevision == FeatureContract.revision,
              document.draft.registry == (try W24Contract.sourceRegistry),
              document.draft.sources.primary.profile == W24Contract.sourceProfile else {
            throw ContractError.invalid("Foreign W24 semantic/source binding")
        }
        guard atoms.count <= document.budgets.nodes else { throw ContractError.limitExceeded("OpenType projection nodes") }
        var expected: [NodeID: NotationNode] = [:], expectedDelimiters: [NodeID: NotationNode] = [:]
        for n in document.draft.nodes {
            if case .atom = n.kind {
                if n.delimiterIntent != nil { expectedDelimiters[n.id] = n }
                else { expected[n.id] = n }
            } else if case .largeOperator = n.kind { expected[n.id] = n }
        }
        var seen = Set<NodeID>(), count = 0
        let cap = min(document.budgets.tokens, document.budgets.drawOperations)
        for atom in atoms {
            guard seen.insert(atom.nodeID).inserted, let n = expected[atom.nodeID],
                  atom.selection == semanticMap else {
                throw ContractError.invalid("O1 atom identity/class/variant mismatch")
            }
            switch n.kind {
            case .atom(_, let role, let cls, let variant):
                guard (role != .text || n.operatorNameAtom != nil), atom.atomClass == cls, atom.variant == variant else {
                    throw ContractError.invalid("O1 atom identity/class/variant mismatch")
                }
            case .largeOperator:
                guard atom.atomClass == .operator, atom.variant == .normal else {
                    throw ContractError.invalid("W23 symbolic operator intent mismatch")
                }
            default: throw ContractError.invalid("O1 atom identity/class/variant mismatch")
            }
            guard atom.scalars.count <= cap - count else { throw ContractError.limitExceeded("O1 aggregate semantic payload") }
            count += atom.scalars.count
        }
        var seenDelimiters = Set<NodeID>()
        for delimiter in delimiters {
            guard seenDelimiters.insert(delimiter.nodeID).inserted,
                  let node = expectedDelimiters[delimiter.nodeID], let intent = node.delimiterIntent,
                  let definition = intent.definition, delimiter.intent == intent,
                  delimiter.selection == semanticMap else {
                throw ContractError.invalid("Foreign O3 delimiter node/intent")
            }
            let logical = definition.logicalText.unicodeScalars.map(\.value)
            guard logical.count <= 1, delimiter.logicalScalar == logical.first else { throw ContractError.invalid("O3 delimiter meaning mismatch") }
            guard count < cap else { throw ContractError.limitExceeded("O3 aggregate semantic payload") }
            count += 1
        }
        guard seenDelimiters == Set(expectedDelimiters.keys),
              delimiters.map(\.nodeID) == document.draft.nodes.filter({ expectedDelimiters[$0.id] != nil }).map(\.id) else {
            throw ContractError.invalid("Incomplete or reordered O3 delimiters")
        }
        guard seen == Set(expected.keys) else { throw ContractError.invalid("Incomplete O1 semantic atom coverage") }
        let originalOrder = document.draft.nodes.compactMap { n -> NodeID? in
            if expected[n.id] != nil { return n.id }; return nil
        }
        guard atoms.map(\.nodeID) == originalOrder else { throw ContractError.invalid("OpenType atom order differs from original document") }
        self.document = document; self.semanticMap = semanticMap; self.producer = producer; self.atoms = atoms
        self.profile = profile; self.delimiters = delimiters
    }
    private enum CodingKeys: String, CodingKey { case document, semanticMap, producer, atoms, profile, delimiters }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(document: c.decode(ValidatedNotationDocument.self, forKey: .document), semanticMap: c.decode(RegistryIdentity.self, forKey: .semanticMap),
            producer: c.decode(String.self, forKey: .producer), atoms: c.decode([OpenTypeSemanticAtom].self, forKey: .atoms),
            profile: c.decode(LayoutProfile.self, forKey: .profile),
            delimiters: c.decodeIfPresent([OpenTypeSemanticDelimiter].self, forKey: .delimiters) ?? [])
    }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(document, forKey: .document); try c.encode(semanticMap, forKey: .semanticMap)
        try c.encode(producer, forKey: .producer); try c.encode(atoms, forKey: .atoms)
        try c.encode(profile, forKey: .profile)
        if !delimiters.isEmpty { try c.encode(delimiters, forKey: .delimiters) }
    }
}
