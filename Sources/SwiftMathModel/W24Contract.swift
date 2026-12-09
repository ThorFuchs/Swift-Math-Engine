import Foundation

/// Explicit finite source contract; selection is not native/consumer/RC1 admission.
public enum W24Contract {
    public static let revision = "W24.EverydaySource.v1"
    public static let schemaVersion = 11
    public static let notationSchemaVersion = 9
    public static let registryRevision = "E24.everyday-source.v1"
    public static let registryDigest = "adc2a0e531f7e804729d68e20c43811516586b2fc23ebeaad7f27e6942bbd5ec"
    public static let sourceProfile = W23Contract.sourceProfile
    public static let katexCommit = W23Contract.katexCommit
    public static let compilerProducer = "W24.B.TeX.everyday.v1"
    public static let openTypeProjectionProducer = "W24.B.OpenType.everyday.v1"
    public static let intrinsicAlphaInput = "𝛼"
    public static let intrinsicAlphaRecipeID = "a08-font-1e8c34ae52ebb007e39d7dce"
    public static let intrinsicAlphaSymbolID = "w24-intrinsic-math-italic-alpha"
    public static var sourceRegistry: RegistryIdentity {
        get throws { try .init(revision:registryRevision,digest:SHA256Digest(registryDigest)) }
    }
    public static func admitsSelectedFontRecipe(_ recipe: FontAtomRecipe) -> Bool {
        W23Contract.admitsSelectedFontRecipe(recipe)
    }
    public static let rc1Admitted = false
}

public struct W24SourceSelection: Codable, Hashable, Sendable {
    public let revision: String
    public let relationInputs: [String]
    public let intrinsicAlphaInput, intrinsicAlphaRecipeID, intrinsicAlphabet: String
    public let authorMacros: Bool
    public init() {
        revision = "W24.EverydaySourceSelection.v1"
        relationInputs = RelationBuiltinDefinition.names
        intrinsicAlphaInput = W24Contract.intrinsicAlphaInput
        intrinsicAlphaRecipeID = W24Contract.intrinsicAlphaRecipeID
        intrinsicAlphabet = "normal-only"; authorMacros = false
    }
    private enum CodingKeys: CodingKey { case revision,relationInputs,intrinsicAlphaInput,intrinsicAlphaRecipeID,intrinsicAlphabet,authorMacros }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        revision = try c.decode(String.self,forKey:.revision); relationInputs = try c.decode([String].self,forKey:.relationInputs)
        intrinsicAlphaInput = try c.decode(String.self,forKey:.intrinsicAlphaInput)
        intrinsicAlphaRecipeID = try c.decode(String.self,forKey:.intrinsicAlphaRecipeID)
        intrinsicAlphabet = try c.decode(String.self,forKey:.intrinsicAlphabet); authorMacros = try c.decode(Bool.self,forKey:.authorMacros)
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        guard try e.encode(self) == e.encode(Self()) else { throw ContractError.invalid("Changed finite W24 source selection") }
    }
}
