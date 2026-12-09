import Foundation
import SwiftMathDigest
import SwiftMathModel

package enum ConstructionRecipe: String, Codable, Hashable, Sendable {
    case fraction, radical, largeOperator, decoration, generalizedFraction
}

package struct CommandDeclaration: Codable, Hashable, Sendable {
    package let spelling: String
    package let requiredMathArguments: Int
    package let optionalMathArguments: Int
    package let recipe: ConstructionRecipe
    package let featureID: String
    package let evidencePath: String
    package let evidenceBlobSHA: String
    package init(spelling: String, requiredMathArguments: Int, optionalMathArguments: Int,
                recipe: ConstructionRecipe, featureID: String, evidencePath: String, evidenceBlobSHA: String) {
        self.spelling = spelling; self.requiredMathArguments = requiredMathArguments
        self.optionalMathArguments = optionalMathArguments; self.recipe = recipe; self.featureID = featureID
        self.evidencePath = evidencePath; self.evidenceBlobSHA = evidenceBlobSHA
    }
}

package struct FeatureRecord: Codable, Hashable, Sendable {
    package let id: String
    package let fixtureIDs: [String]
    package let parse: CapabilityState
    package let normalization: CapabilityState
    package let compatibilityLayout: CapabilityState
    package let openTypeLayout: CapabilityState
    package let coreExport: CapabilityState
    package let quartz: CapabilityState
}

package struct SymbolDeclaration: Codable, Hashable, Sendable {
    package let id: String
    package let input: String
    package let text: String
    package let role: AtomRole
    package let atomClass: AtomClass
    package let variant: MathVariant
    package let limits: LimitsPolicy?
    package let evidencePath: String
    package let evidenceBlobSHA: String
    package let limitsEvidencePath: String?
    package let limitsEvidenceBlobSHA: String?
    package let compatibilityFace: KaTeXAtomFace?
    package let builtinAlias: PinnedBuiltinDefinition?
    package let coreText: String?
    package let fontRecipeID: String?
}

/// A bounded contract registry, not a complete grammar or a claim of implementation.
package struct RegistryManifest: Codable, Hashable, Sendable {
    package let schemaVersion: Int
    package let w24Practical: W24SourceSelection?
    package let revision: String
    package let sourceProfile: SourceProfile
    package let upstreamCommit: String
    package let commands: [CommandDeclaration]
    package let features: [FeatureRecord]
    package let symbols: [SymbolDeclaration]
    package let atomContractRevision: String?
    package let fontStyle: FontStyleRegistry?
    package let operatorDelimiter: OperatorDelimiterRegistry?
    package let table: TableRegistry?
    package let authoring: AuthoringRegistry?
    package let featureFamily: FeatureFamilyRegistry?
    package let rawDataPilot: RawDataPilotDeclaration?
}

package struct RegistrySnapshot: Hashable, Sendable {
    package let identity: RegistryIdentity
    package let manifest: RegistryManifest
    package init(identity: RegistryIdentity, manifest: RegistryManifest) throws {
        let modernSource = manifest.schemaVersion == W23Contract.schemaVersion
            || manifest.schemaVersion == RawDataContract.registrySchemaVersion || manifest.schemaVersion == W24Contract.schemaVersion
        if modernSource {
            if manifest.schemaVersion == W24Contract.schemaVersion { try Self.validateW24Manifest(identity:identity,manifest:manifest) }
            else { try Self.validateW23Manifest(identity: identity, manifest: manifest) }
        }
        guard (modernSource || manifest.schemaVersion == EngineContract.schemaVersion || manifest.schemaVersion == GreekAtomContract.schemaVersion
                || manifest.schemaVersion == SymbolAtomContract.schemaVersion || manifest.schemaVersion == FontStyleContract.schemaVersion
                || manifest.schemaVersion == OperatorDelimiterContract.schemaVersion || manifest.schemaVersion == TableContract.schemaVersion || manifest.schemaVersion == AuthoringContract.schemaVersion
                || manifest.schemaVersion == FeatureContract.schemaVersion),
              manifest.revision == identity.revision, !manifest.revision.isEmpty,
              (modernSource || (manifest.sourceProfile == .katex019 && manifest.upstreamCommit == EngineContract.katexCommit)) else {
            throw ContractError.invalid("Registry schema/revision/source pin mismatch")
        }
        guard manifest.schemaVersion == RawDataContract.registrySchemaVersion || manifest.rawDataPilot == nil else {
            throw ContractError.invalid("Raw data declaration requires its exact separate pilot registry")
        }
        guard manifest.schemaVersion == W24Contract.schemaVersion || manifest.w24Practical == nil else { throw ContractError.invalid("W24 selection in historical registry") }
        let extended = manifest.symbols.contains { $0.compatibilityFace != nil || $0.builtinAlias != nil || $0.coreText != nil }
        guard (manifest.schemaVersion == 1 && manifest.atomContractRevision == nil && !extended)
            || (manifest.schemaVersion == 2 && manifest.atomContractRevision == GreekAtomContract.revision && extended)
            || (manifest.schemaVersion == 3 && manifest.atomContractRevision == SymbolAtomContract.revision && extended)
            || (manifest.schemaVersion == 4 && manifest.atomContractRevision == FontStyleContract.revision && manifest.fontStyle != nil && manifest.operatorDelimiter == nil)
            || (manifest.schemaVersion == 5 && manifest.atomContractRevision == OperatorDelimiterContract.revision && manifest.fontStyle != nil && manifest.operatorDelimiter != nil)
            || (manifest.schemaVersion == 6 && manifest.atomContractRevision == TableContract.revision && manifest.fontStyle != nil && manifest.operatorDelimiter != nil && manifest.table != nil && manifest.authoring == nil)
            || (manifest.schemaVersion == 7 && manifest.atomContractRevision == AuthoringContract.revision && manifest.fontStyle != nil && manifest.operatorDelimiter != nil && manifest.table != nil && manifest.authoring != nil)
            || ((manifest.schemaVersion == 8 || modernSource) && manifest.atomContractRevision == FeatureContract.revision && manifest.fontStyle != nil && manifest.operatorDelimiter != nil && manifest.table != nil && manifest.authoring != nil && manifest.featureFamily != nil) else {
            throw ContractError.invalid("Registry atom extension/schema mismatch")
        }
        guard manifest.schemaVersion >= 4 || (manifest.fontStyle == nil && manifest.operatorDelimiter == nil && !manifest.symbols.contains { $0.fontRecipeID != nil }) else {
            throw ContractError.invalid("Font/style registry requires schema4")
        }
        try manifest.fontStyle?.validate()
        guard manifest.schemaVersion == TableContract.schemaVersion || manifest.schemaVersion == AuthoringContract.schemaVersion || manifest.schemaVersion == FeatureContract.schemaVersion || modernSource || manifest.table == nil else {
            throw ContractError.invalid("Table registry requires exact table or authoring schema")
        }
        try manifest.table?.validate()
        guard manifest.schemaVersion == AuthoringContract.schemaVersion || manifest.schemaVersion == FeatureContract.schemaVersion || modernSource || manifest.authoring == nil else { throw ContractError.invalid("Authoring registry requires schema7") }
        try manifest.authoring?.validate()
        guard manifest.schemaVersion == FeatureContract.schemaVersion || modernSource || (manifest.featureFamily == nil && !manifest.commands.contains { $0.recipe == .decoration || $0.recipe == .generalizedFraction }) else { throw ContractError.invalid("Feature registry requires schema8") }
        try manifest.featureFamily?.validate(commands: manifest.commands)
        if manifest.schemaVersion == 5 || manifest.schemaVersion == 6 || manifest.schemaVersion == 7 || manifest.schemaVersion == 8 || modernSource { _ = try manifest.operatorDelimiter?.selection(registry: identity, fontStyle: try .init(registry: identity, recipeIDs: manifest.fontStyle!.recipeIDs)) }
        let fontContext = manifest.schemaVersion >= 4
        let featureIDs = manifest.features.map(\.id)
        guard !featureIDs.isEmpty, !featureIDs.contains(""), Set(featureIDs).count == featureIDs.count,
              Set(manifest.commands.map(\.spelling)).count == manifest.commands.count else {
            throw ContractError.invalid("Duplicate or empty registry identities")
        }
        for declaration in manifest.commands {
            guard declaration.spelling.hasPrefix("\\"), declaration.spelling.count > 1,
                  ((0...2).contains(declaration.requiredMathArguments) || ((manifest.schemaVersion == 8 || modernSource) && declaration.spelling == "\\genfrac" && declaration.requiredMathArguments == 6)),
                  (0...1).contains(declaration.optionalMathArguments), featureIDs.contains(declaration.featureID),
                  !declaration.evidencePath.isEmpty, declaration.evidenceBlobSHA.utf8.count == 40 else {
                throw ContractError.invalid("Invalid bounded command declaration")
            }
        }
        guard Set(manifest.symbols.map(\.id)).count == manifest.symbols.count,
              Set(manifest.symbols.map(\.input)).count == manifest.symbols.count else {
            throw ContractError.invalid("Duplicate symbol identities/spellings")
        }
        for symbol in manifest.symbols {
            guard symbol.coreText == nil || ((fontContext || manifest.atomContractRevision == SymbolAtomContract.revision)
                && symbol.compatibilityFace != nil && symbol.coreText?.isEmpty == false) else {
                throw ContractError.invalid("Core semantic text requires explicit symbol schema/face")
            }
            guard !symbol.id.isEmpty, !symbol.input.isEmpty, !symbol.text.isEmpty,
                  !symbol.evidencePath.isEmpty, symbol.evidenceBlobSHA.utf8.count == 40,
                  symbol.limits == nil || symbol.atomClass == .operator else {
                throw ContractError.invalid("Invalid symbol declaration")
            }
            if let face = symbol.compatibilityFace {
                guard ((fontContext || manifest.atomContractRevision == SymbolAtomContract.revision)
                    ? SymbolAtomContract.admits(text: symbol.text, role: symbol.role, atomClass: symbol.atomClass,
                        variant: symbol.variant, compatibilityFace: face, coreText: symbol.coreText)
                    : face.admits(text: symbol.text, role: symbol.role, atomClass: symbol.atomClass, variant: symbol.variant)),
                      symbol.limits == nil else { throw ContractError.invalid("Invalid registry compatibility face tuple") }
            }
            if let id = symbol.fontRecipeID {
                guard fontContext, manifest.fontStyle?.recipeIDs.contains(id) == true,
                      let recipe = FontStyleContract.recipe(id: id),
                      (recipe.requestedAlphabet == nil || (manifest.schemaVersion == W24Contract.schemaVersion
                        && symbol.input.utf8.elementsEqual(W24Contract.intrinsicAlphaInput.utf8)
                        && symbol.id == W24Contract.intrinsicAlphaSymbolID && id == W24Contract.intrinsicAlphaRecipeID
                        && recipe.requestedAlphabet == .normal)),
                      recipe.source.text.utf8.elementsEqual(symbol.text.utf8), recipe.source.role == symbol.role,
                      recipe.source.atomClass == symbol.atomClass, recipe.source.variant == symbol.variant,
                      recipe.source.compatibilityFace == symbol.compatibilityFace, recipe.source.coreText == symbol.coreText else {
                    throw ContractError.invalid("Literal font symbol is outside the finite recipe selection")
                }
            }
            if let alias = symbol.builtinAlias {
                try alias.validate()
                guard alias.coreText == nil || manifest.atomContractRevision == FeatureContract.revision,
                      symbol.input == alias.macroName, symbol.text == alias.text, symbol.variant == alias.variant, symbol.coreText == alias.coreText,
                      symbol.role == .identifier, symbol.atomClass == .ordinary,
                      symbol.compatibilityFace == alias.compatibilityFace,
                      symbol.evidencePath == alias.path, symbol.evidenceBlobSHA == alias.blobSHA,
                      manifest.symbols.contains(where: { $0.input == alias.target && $0.text == alias.text
                          && (alias.coreText == nil || ($0.coreText == alias.coreText && $0.compatibilityFace == alias.compatibilityFace))
                          && $0.builtinAlias == nil }) else {
                    throw ContractError.invalid("Invalid finite alias declaration/target")
                }
            }
            if symbol.limits != nil {
                guard let path = symbol.limitsEvidencePath, !path.isEmpty,
                      symbol.limitsEvidenceBlobSHA?.utf8.count == 40 else {
                    throw ContractError.invalid("Missing operator-limits provenance")
                }
            }
        }
        self.identity = identity; self.manifest = manifest
    }
    package func command(named spelling: String) -> CommandDeclaration? {
        manifest.commands.first { $0.spelling == spelling }
    }
    package func feature(_ id: String) -> FeatureRecord? { manifest.features.first { $0.id == id } }
    package func symbol(for input: String) -> SymbolDeclaration? { manifest.symbols.first { $0.input.utf8.elementsEqual(input.utf8) } }

    /// Explicit E08 data snapshot. Actual execution requires matching new C context/profile/card.
    package static func symbolsMain() throws -> Self {
        let data = try symbolsMainManifestData(), identity = try symbolsMainIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("SymbolsMain registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var symbolsMainIdentity: RegistryIdentity {
        get throws { try .init(revision: "E08.symbols-main.v1", digest: SHA256Digest("851f03ad0fcf499c4bac4c1fb9ff405cbb027d5b3f46c9185829a0c06792db7f")) }
    }
    package static func symbolsMainManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e08-symbols-main", withExtension: "json") else {
            throw ContractError.invalid("Missing E08 SymbolsMain registry")
        }
        return try Data(contentsOf: url)
    }

    /// Explicit E08 data snapshot. Actual execution requires matching new C context/profile/card.
    package static func symbolsAMS() throws -> Self {
        let data = try symbolsAMSManifestData(), identity = try symbolsAMSIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("SymbolsAMS registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var symbolsAMSIdentity: RegistryIdentity {
        get throws { try .init(revision: "E08.symbols-ams.v1", digest: SHA256Digest("ed98add1962633b690dbf040121b38bc7f46fe5014dfbd7288767f5913a0b83e")) }
    }
    package static func symbolsAMSManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e08-symbols-ams", withExtension: "json") else {
            throw ContractError.invalid("Missing E08 SymbolsAMS registry")
        }
        return try Data(contentsOf: url)
    }

    /// Explicit E08 data snapshot. Actual execution requires matching new C context/profile/card.
    package static func symbolsAll() throws -> Self {
        let data = try symbolsAllManifestData(), identity = try symbolsAllIdentity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("SymbolsAll registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var symbolsAllIdentity: RegistryIdentity {
        get throws { try .init(revision: "E08.symbols-all.v1", digest: SHA256Digest("0d45a89201300f34fa38e6926c70ec55d0db9d128940908fcdefcc6f942c03a7")) }
    }
    package static func symbolsAllManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e08-symbols-all", withExtension: "json") else {
            throw ContractError.invalid("Missing E08 SymbolsAll registry")
        }
        return try Data(contentsOf: url)
    }

    // Explicit E07 data contexts. A snapshot declares inputs; it does not
    // certify compiler/native implementation. Frozen helpers below do not move.
    package static func greek95() throws -> Self {
        let data = try greek95ManifestData(), identity = try greek95Identity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("Greek95 registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var greek95Identity: RegistryIdentity {
        get throws { try .init(revision: "E07.greek95.v1", digest: SHA256Digest("e1461b8aa91f2803585643fa53acd20aec2a291796efe7975409b18b89e37808")) }
    }
    package static func greek95ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e07-greek95", withExtension: "json") else {
            throw ContractError.invalid("Missing E07 Greek95 registry")
        }
        return try Data(contentsOf: url)
    }

    package static func greek98() throws -> Self {
        let data = try greek98ManifestData(), identity = try greek98Identity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("Greek98 registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var greek98Identity: RegistryIdentity {
        get throws { try .init(revision: "E07.greek98.v1", digest: SHA256Digest("5d6992e6a890a88910c15d6bac49d88d210cfc6c2b0c1ac024ab22b8e9749580")) }
    }
    package static func greek98ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e07-greek98", withExtension: "json") else {
            throw ContractError.invalid("Missing E07 Greek98 registry")
        }
        return try Data(contentsOf: url)
    }

    package static func greek123() throws -> Self {
        let data = try greek123ManifestData(), identity = try greek123Identity
        guard Digest.hex(Digest.sha256(data)) == identity.digest.hex else {
            throw ContractError.invalid("Greek123 registry bytes mismatch")
        }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var greek123Identity: RegistryIdentity {
        get throws { try .init(revision: "E07.greek123.v1", digest: SHA256Digest("090903e77fa50344565d84debc1a91ac0b2b0614b7ae9fd6f32ac668048926a3")) }
    }
    package static func greek123ManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e07-greek123", withExtension: "json") else {
            throw ContractError.invalid("Missing E07 Greek123 registry")
        }
        return try Data(contentsOf: url)
    }

    /// E06's explicit ordinary-ASCII selection. selected() remains the frozen E05
    /// context consumed by B/L/P; callers opt in together with E06's actual cards.
    package static func ordinaryASCII() throws -> Self {
        let data = try ordinaryASCIIManifestData(), identity = try ordinaryASCIIIdentity
        let digest = Digest.hex(Digest.sha256(data))
        guard digest == identity.digest.hex else { throw ContractError.invalid("ASCII registry bytes mismatch") }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var ordinaryASCIIIdentity: RegistryIdentity {
        get throws {
            try RegistryIdentity(revision: "E06.ordinary-ascii.v1",
                digest: SHA256Digest("153637c3d02575521cf851fdb55ae62f48bca8975f825cc0908dbb52d26de0a3"))
        }
    }
    package static func ordinaryASCIIManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e06-ascii", withExtension: "json") else {
            throw ContractError.invalid("Missing E06 ASCII registry")
        }
        return try Data(contentsOf: url)
    }

    /// E-selected additive registry. Historical firstSlice APIs deliberately remain frozen
    /// for E03/E04 reports and P03 reproduction; callers opt in with this exact identity.
    package static func selected() throws -> Self {
        let data = try selectedManifestData()
        let identity = try selectedIdentity
        let digest = Digest.hex(Digest.sha256(data))
        guard digest == identity.digest.hex else { throw ContractError.invalid("Selected registry bytes mismatch") }
        return try Self(identity: identity, manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var selectedIdentity: RegistryIdentity {
        get throws {
            try RegistryIdentity(revision: "E05.six-symbols.v1",
                                 digest: SHA256Digest("b08902320b93f1f4376ba7c0406fcb785e3aad116bef8a586e45ca796122c298"))
        }
    }
    package static func selectedManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "e05-symbols", withExtension: "json") else {
            throw ContractError.invalid("Missing E05 selected registry")
        }
        return try Data(contentsOf: url)
    }

    /// The resource bytes are checked against this admitted digest by the release validator.
    /// For externally supplied manifests, the caller must verify the supplied digest before construction.
    package static func firstSlice() throws -> Self {
        let data = try firstSliceManifestData()
        return try Self(identity: firstSliceIdentity,
                        manifest: JSONDecoder().decode(RegistryManifest.self, from: data))
    }
    package static var firstSliceIdentity: RegistryIdentity {
        get throws {
            try RegistryIdentity(revision: "E00.2.first-slice.v1",
                                 digest: SHA256Digest("d65991d76f168c313a670f2437641e6a92e28249006a0ac6ee8b0377f9bbb4f7"))
        }
    }
    package static func firstSliceManifestData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "first-slice", withExtension: "json") else {
            throw ContractError.invalid("Missing first-slice contract registry")
        }
        return try Data(contentsOf: url)
    }
}
