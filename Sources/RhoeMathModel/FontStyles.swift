import Foundation

/// Finite mathematical alphabets, not an arbitrary font picker or CSS style.
public enum MathAlphabet: String, Codable, Hashable, Sendable {
    case roman, textItalic, bold, normal, sansItalic, doubleStruck
    case calligraphic, fraktur, script, sans, typewriter, boldSymbol
}

/// Physical and lookup roles are explicit and independent. Historical atom faces stay closed.
public enum KaTeXFontFace: String, Codable, Hashable, Sendable, CaseIterable {
    case mainRegular = "Main-Regular", mainBold = "Main-Bold"
    case mainItalic = "Main-Italic", mainBoldItalic = "Main-BoldItalic"
    case mathItalic = "Math-Italic", mathBoldItalic = "Math-BoldItalic"
    case amsRegular = "AMS-Regular", caligraphicRegular = "Caligraphic-Regular"
    case caligraphicBold = "Caligraphic-Bold", frakturRegular = "Fraktur-Regular"
    case frakturBold = "Fraktur-Bold", sansRegular = "SansSerif-Regular"
    case sansBold = "SansSerif-Bold", sansItalic = "SansSerif-Italic"
    case scriptRegular = "Script-Regular", typewriterRegular = "Typewriter-Regular"
    case size1 = "Size1-Regular", size2 = "Size2-Regular", size3 = "Size3-Regular", size4 = "Size4-Regular"
}

public enum FontMetricPolicy: String, Codable, Hashable, Sendable {
    case strict, boldFrakturRegularMetrics, boldFrakturPhysicalAdvance, boldFrakturPhysicalMetrics, wideBoldItalicPhysicalMetrics, degreeLogicalAdvance
}
public enum FontRecipeSourceKind: String, Codable, Hashable, Sendable { case registered, wideLiteral, companion }
public enum FontCorrectionPolicy: String, Codable, Hashable, Sendable {
    case raw, textFamilyAdjacency
}
public enum FontRecipeNativeGap: String, Codable, Hashable, Sendable { case missingBundledGlyph, missingLookupMetrics, unpinnedFallback }
public enum CoreLetterStyle: String, Codable, Hashable, Sendable {
    case automaticItalic, normal
}

/// Original registered semantic/physical atom before an alphabet is resolved.
public struct FontSourceAtom: Codable, Hashable, Sendable {
    public let text: String
    public let role: AtomRole
    public let atomClass: AtomClass
    public let variant: MathVariant
    public let compatibilityFace: KaTeXAtomFace?
    public let coreText: String?
    public init(text: String, role: AtomRole, atomClass: AtomClass, variant: MathVariant,
                compatibilityFace: KaTeXAtomFace? = nil, coreText: String? = nil) {
        self.text = text; self.role = role; self.atomClass = atomClass; self.variant = variant
        self.compatibilityFace = compatibilityFace; self.coreText = coreText
    }
}

/// Exact finite recipe. An instance alone is not admission: it must match the released table byte-for-byte.
public struct FontAtomRecipe: Codable, Hashable, Sendable {
    public let id: String
    public let requestedAlphabet: MathAlphabet?
    public let source: FontSourceAtom
    public let sourceKind: FontRecipeSourceKind?
    public let logicalText: String
    public let nativeGap: FontRecipeNativeGap?
    public let physicalFace: KaTeXFontFace
    public let physicalScalar: UInt32
    public let metricFace: KaTeXFontFace
    public let metricScalar: UInt32
    public let metricPolicy: FontMetricPolicy
    public let correction: FontCorrectionPolicy
    public let coreLetterStyle: CoreLetterStyle
    public let evidencePath: String
    public let evidenceBlobSHA: String
    public init(id: String, requestedAlphabet: MathAlphabet?, source: FontSourceAtom,
                sourceKind: FontRecipeSourceKind? = nil, logicalText: String, nativeGap: FontRecipeNativeGap? = nil, physicalFace: KaTeXFontFace, physicalScalar: UInt32,
                metricFace: KaTeXFontFace, metricScalar: UInt32, metricPolicy: FontMetricPolicy = .strict,
                correction: FontCorrectionPolicy = .raw, coreLetterStyle: CoreLetterStyle = .normal,
                evidencePath: String, evidenceBlobSHA: String) {
        self.id = id; self.requestedAlphabet = requestedAlphabet; self.source = source; self.sourceKind = sourceKind
        self.logicalText = logicalText; self.nativeGap = nativeGap; self.physicalFace = physicalFace; self.physicalScalar = physicalScalar
        self.metricFace = metricFace; self.metricScalar = metricScalar; self.metricPolicy = metricPolicy
        self.correction = correction; self.coreLetterStyle = coreLetterStyle
        self.evidencePath = evidencePath; self.evidenceBlobSHA = evidenceBlobSHA
    }
    public var physicalText: String { UnicodeScalar(physicalScalar).map(String.init) ?? "" }
}

public enum FontStyleContract {
    public static let revision = "W09.FONTSTYLE.v1"
    public static let schemaVersion = 4
    /// Closed immutable data; the early typed seam intentionally admits no font recipes until reviewed data is joined.
    public static let recipes: [FontAtomRecipe] = {
        guard let url = Bundle.module.url(forResource: "font-style-recipes", withExtension: "json"),
              let data = try? Data(contentsOf: url), let base = try? JSONDecoder().decode([FontAtomRecipe].self, from: data),
              let supplementURL = Bundle.module.url(forResource: "font-style-dotless-recipes", withExtension: "json"),
              let supplementData = try? Data(contentsOf: supplementURL),
              let supplement = try? JSONDecoder().decode([FontAtomRecipe].self, from: supplementData) else { return [] }
        let values = base + supplement
        guard
              Set(values.map(\.id)).count == values.count else { return [] }
        let keys = values.compactMap { try? resolutionKey(source: $0.source, requestedAlphabet: $0.requestedAlphabet) }
        guard keys.count == values.count else { return [] }
        return values
    }()
    public static func resolutionKey(source: FontSourceAtom, requestedAlphabet: MathAlphabet?) throws -> Data {
        var key = Data((requestedAlphabet?.rawValue ?? "intrinsic").utf8); key.append(0)
        key.append(try InspectionEncoding.encode(source)); return key
    }
    private static let byResolution = Dictionary(grouping: recipes) {
        try! resolutionKey(source: $0.source, requestedAlphabet: $0.requestedAlphabet)
    }
    /// Context-free resolution fails closed when immutable releases differ.
    public static func recipe(source: FontSourceAtom, requestedAlphabet: MathAlphabet?) -> FontAtomRecipe? {
        guard let key = try? resolutionKey(source: source, requestedAlphabet: requestedAlphabet) else { return nil }
        let values = byResolution[key] ?? []
        return values.count == 1 ? values.first : nil
    }
    public static func recipes(source: FontSourceAtom, requestedAlphabet: MathAlphabet?) -> [FontAtomRecipe] {
        guard let key = try? resolutionKey(source: source, requestedAlphabet: requestedAlphabet) else { return [] }
        return byResolution[key] ?? []
    }
    public static func validateResolutionKeys(recipeIDs: [String]) throws {
        let values = recipeIDs.compactMap { recipe(id: $0) }
        let keys = try values.map { try resolutionKey(source: $0.source, requestedAlphabet: $0.requestedAlphabet) }
        guard values.count == recipeIDs.count, Set(keys).count == keys.count else {
            throw ContractError.invalid("Selected font context has unknown or ambiguous source resolution keys")
        }
    }
    private static let byID = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, $0) })
    private static let encodedByID = Dictionary(uniqueKeysWithValues: recipes.compactMap { recipe -> (String, Data)? in
        guard let bytes = try? InspectionEncoding.encode(recipe) else { return nil }; return (recipe.id, bytes)
    })
    public static func recipe(id: String) -> FontAtomRecipe? { byID[id] }
    public static func admits(_ recipe: FontAtomRecipe) -> Bool {
        guard let expectedBytes = encodedByID[recipe.id], let actualBytes = try? InspectionEncoding.encode(recipe) else { return false }
        return actualBytes == expectedBytes
    }
}

/// Exact selected recipe authority passed from Catalog to C without a Catalog dependency.
public struct FontStyleSelection: Codable, Hashable, Sendable {
    public let registry: RegistryIdentity
    public let recipeIDs: [String]
    public init(registry: RegistryIdentity, recipeIDs: [String]) throws {
        guard !recipeIDs.isEmpty, Set(recipeIDs).count == recipeIDs.count,
              recipeIDs.allSatisfy({ FontStyleContract.recipe(id: $0) != nil }) else {
            throw ContractError.invalid("Empty, duplicate or unknown selected font recipes")
        }
        try FontStyleContract.validateResolutionKeys(recipeIDs: recipeIDs)
        self.registry = registry; self.recipeIDs = recipeIDs.sorted()
    }
    public var recipes: [FontAtomRecipe] { recipeIDs.compactMap { FontStyleContract.recipe(id: $0) } }
    private enum CodingKeys: String, CodingKey { case registry, recipeIDs }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(registry: c.decode(RegistryIdentity.self, forKey: .registry), recipeIDs: c.decode([String].self, forKey: .recipeIDs))
    }
}
