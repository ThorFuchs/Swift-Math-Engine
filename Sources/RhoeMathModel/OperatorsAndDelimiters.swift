import Foundation

/// Finite W10 semantics. These declarations describe intent; admission still needs
/// an explicit registry, physical selection, backend and execution card.
public enum OperatorSemanticKind: String, Codable, Hashable, Sendable {
    case symbol, builtInName, operatorNameBody, mathopBody
}
public struct OperatorDefinition: Codable, Hashable, Sendable {
    public let id: String
    public let input: String
    public let canonicalID: String
    public let kind: OperatorSemanticKind
    public let logicalText: String
    public let defaultLimits: Bool
    public let alwaysHandleSupSub: Bool
    public let growsInDisplay: Bool
    public let allowedInPrimitiveArgument: Bool
    public let expansion: String?
    public let evidencePath: String
    public let evidenceBlobSHA: String
}
public enum OperatorLimitControlKind: String, Codable, Hashable, Sendable { case limits, nolimits }
public struct OperatorLimitControl: Codable, Hashable, Sendable {
    public let kind: OperatorLimitControlKind
    public let span: SourceSpan
    /// Only an authenticated finite compound may supply a non-authored control.
    public let definitionID: String?
    public init(kind: OperatorLimitControlKind, span: SourceSpan, definitionID: String? = nil) {
        self.kind = kind; self.span = span; self.definitionID = definitionID
    }
}
public struct OperatorIntent: Codable, Hashable, Sendable {
    public let definitionID: String
    public let controls: [OperatorLimitControl]
    public init(definitionID: String, controls: [OperatorLimitControl] = []) {
        self.definitionID = definitionID; self.controls = controls
    }
    public var definition: OperatorDefinition? { OperatorDelimiterContract.operatorDefinition(id: definitionID) }
    public var limits: Bool {
        guard let definition else { return false }
        // Plain operatorname consumes controls without changing their force.
        if definition.kind == .operatorNameBody && !definition.alwaysHandleSupSub { return definition.defaultLimits }
        return controls.last.map { $0.kind == .limits } ?? definition.defaultLimits
    }
    public var alwaysHandleSupSub: Bool {
        guard let definition else { return false }
        return definition.alwaysHandleSupSub || (definition.kind != .operatorNameBody && !controls.isEmpty)
    }
    /// Separate pinned op/operatorname delegation rules, including the inline
    /// explicit-both-scripts Core policy. Never derive this from a reference XML tag.
    public func usesLimits(in style: MathStyle) -> Bool {
        guard let definition else { return false }
        if definition.kind == .operatorNameBody {
            return alwaysHandleSupSub && (style == .display || limits)
        }
        return limits && (style == .display || alwaysHandleSupSub)
    }
}

public enum DelimiterSide: String, Codable, Hashable, Sendable { case fixed, left, middle, right }
public enum DelimiterNullPolicy: String, Codable, Hashable, Sendable { case zero, texNullSpace }
public struct DelimiterDefinition: Codable, Hashable, Sendable {
    public let id: String
    public let input: String
    public let logicalText: String
    public let evidencePath: String
    public let evidenceBlobSHA: String
}
public struct FixedDelimiterCommand: Codable, Hashable, Sendable {
    public let spelling: String
    public let size: Int
    public let atomClass: AtomClass
    public let evidencePath: String
    public let evidenceBlobSHA: String
}
public enum DelimiterSizeIntent: Codable, Hashable, Sendable {
    case fixed(command: String, size: Int)
    /// A grouped middle is still owned, but the pinned HTML builder does not
    /// expose its marker to the outer fence's sizing pass.
    case automatic(fence: NodeID, participatesInSizing: Bool)
}
public struct DelimiterIntent: Codable, Hashable, Sendable {
    public let definitionID: String
    public let side: DelimiterSide
    public let atomClass: AtomClass
    public let size: DelimiterSizeIntent
    public init(definitionID: String, side: DelimiterSide, atomClass: AtomClass, size: DelimiterSizeIntent) {
        self.definitionID = definitionID; self.side = side; self.atomClass = atomClass; self.size = size
    }
    public var definition: DelimiterDefinition? { OperatorDelimiterContract.delimiterDefinition(id: definitionID) }
    public var nullPolicy: DelimiterNullPolicy { side == .fixed ? .zero : .texNullSpace }
}
/// A fence is a row with exactly [left, body, right] children. Middle nodes stay
/// inside that real body tree and authenticate their nearest enclosing fence.
public struct FenceIntent: Codable, Hashable, Sendable {
    public let left: NodeID
    public let body: NodeID
    public let right: NodeID
    public init(left: NodeID, body: NodeID, right: NodeID) { self.left = left; self.body = body; self.right = right }
}
public struct OperatorNameAtomIntent: Codable, Hashable, Sendable {
    public let sourceText: String
    public let normalizedText: String
    public let owner: NodeID
    public let glyphRecipeID: String
    public init(sourceText: String, normalizedText: String, owner: NodeID, glyphRecipeID: String) {
        self.sourceText = sourceText; self.normalizedText = normalizedText; self.owner = owner; self.glyphRecipeID = glyphRecipeID
    }
}
public enum MathGlueIntent: String, Codable, Hashable, Sendable {
    case thin, medium, thick, negativeThin, space
    public var mu: Double {
        switch self { case .thin: 3; case .medium: 4; case .thick: 5; case .negativeThin: -3; case .space: 6 }
    }
}
public enum OperatorGlyphMetricPolicy: String, Codable, Hashable, Sendable {
    case strict, multipleIntegralPhysicalAdvance, operatorNameSubstitution
}
public struct OperatorNameGlyphKey: Codable, Hashable, Sendable {
    public let sourceText: String
    public let normalizedText: String
    public let face: KaTeXFontFace
    public init(sourceText: String, normalizedText: String, face: KaTeXFontFace) {
        self.sourceText = sourceText; self.normalizedText = normalizedText; self.face = face
    }
}
public struct OperatorGlyphRecipe: Codable, Hashable, Sendable {
    public let id: String
    public let physicalFace: KaTeXFontFace
    public let physicalScalar: UInt32
    public let metricFace: KaTeXFontFace
    public let metricScalar: UInt32
    public let metricPolicy: OperatorGlyphMetricPolicy
    public let evidencePath: String
    public let evidenceBlobSHA: String
    public let nameKey: OperatorNameGlyphKey?
}
public struct OperatorDelimiterSelection: Codable, Hashable, Sendable {
    public let registry: RegistryIdentity
    public let fontStyle: FontStyleSelection
    public let operatorIDs: [String]
    public let delimiterIDs: [String]
    public let fixedCommands: [String]
    public let glyphRecipeIDs: [String]
    public init(registry: RegistryIdentity, fontStyle: FontStyleSelection, operatorIDs: [String],
                delimiterIDs: [String], fixedCommands: [String], glyphRecipeIDs: [String]) throws {
        guard fontStyle.registry == registry else { throw ContractError.invalid("Mixed operator/font selection authority") }
        for ids in [operatorIDs, delimiterIDs, fixedCommands, glyphRecipeIDs] {
            guard Set(ids).count == ids.count else { throw ContractError.invalid("Duplicate operator/delimiter selection") }
        }
        guard operatorIDs.allSatisfy({ OperatorDelimiterContract.operatorDefinition(id: $0) != nil }),
              delimiterIDs.allSatisfy({ OperatorDelimiterContract.delimiterDefinition(id: $0) != nil }),
              fixedCommands.allSatisfy({ OperatorDelimiterContract.fixedCommand($0) != nil }),
              glyphRecipeIDs.allSatisfy({ OperatorDelimiterContract.glyphRecipe(id: $0) != nil }) else {
            throw ContractError.invalid("Unknown finite operator/delimiter selection")
        }
        let keys = glyphRecipeIDs.compactMap { OperatorDelimiterContract.glyphRecipe(id: $0)?.nameKey }
        guard Set(keys).count == keys.count else { throw ContractError.invalid("Ambiguous selected operator-name source keys") }
        self.registry = registry; self.fontStyle = fontStyle; self.operatorIDs = operatorIDs
        self.delimiterIDs = delimiterIDs; self.fixedCommands = fixedCommands; self.glyphRecipeIDs = glyphRecipeIDs
    }
    public var glyphRecipes: [OperatorGlyphRecipe] { glyphRecipeIDs.compactMap { OperatorDelimiterContract.glyphRecipe(id: $0) } }
    private enum CodingKeys: CodingKey { case registry, fontStyle, operatorIDs, delimiterIDs, fixedCommands, glyphRecipeIDs }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(registry: c.decode(RegistryIdentity.self, forKey: .registry),
            fontStyle: c.decode(FontStyleSelection.self, forKey: .fontStyle), operatorIDs: c.decode([String].self, forKey: .operatorIDs),
            delimiterIDs: c.decode([String].self, forKey: .delimiterIDs), fixedCommands: c.decode([String].self, forKey: .fixedCommands),
            glyphRecipeIDs: c.decode([String].self, forKey: .glyphRecipeIDs))
    }
}

public enum OperatorDelimiterContract {
    public static let revision = "W10.OPDELIM.v1"
    public static let schemaVersion = 5
    private struct Definitions: Decodable {
        let operators: [OperatorDefinition]
        let delimiters: [DelimiterDefinition]
        let fixedCommands: [FixedDelimiterCommand]
        let glyphRecipes: [OperatorGlyphRecipe]
    }
    private static let definitions: Definitions? = {
        guard let u = Bundle.module.url(forResource: "operator-delimiter-definitions", withExtension: "json"),
              let d = try? Data(contentsOf: u), let v = try? JSONDecoder().decode(Definitions.self, from: d),
              Set(v.operators.map(\.id)).count == v.operators.count,
              Set(v.delimiters.map(\.id)).count == v.delimiters.count,
              Set(v.fixedCommands.map(\.spelling)).count == v.fixedCommands.count,
              Set(v.glyphRecipes.map(\.id)).count == v.glyphRecipes.count else { return nil }
        for r in v.glyphRecipes {
            guard UnicodeScalar(r.physicalScalar) != nil, UnicodeScalar(r.metricScalar) != nil,
                  r.evidencePath == "src/fontMetricsData.js", r.evidenceBlobSHA == "255724505a0fc5e9ef674efb5a2325ff47840c7f",
                  r.physicalFace == r.metricFace else { return nil }
            switch r.metricPolicy {
            case .strict: guard r.physicalScalar == r.metricScalar else { return nil }
            case .multipleIntegralPhysicalAdvance:
                guard [KaTeXFontFace.size1, .size2].contains(r.physicalFace), [UInt32(0x222c), 0x222d].contains(r.physicalScalar),
                      r.physicalScalar == r.metricScalar, r.nameKey == nil else { return nil }
            case .operatorNameSubstitution:
                guard r.physicalFace == .mainRegular,
                      (r.physicalScalar == 45 && r.metricScalar == 0x2212) || (r.physicalScalar == 42 && r.metricScalar == 0x2217),
                      r.nameKey != nil else { return nil }
            }
            if let key = r.nameKey {
                guard key.face == r.physicalFace, key.sourceText.unicodeScalars.map(\.value) == [r.metricScalar],
                      key.normalizedText.unicodeScalars.map(\.value) == [r.physicalScalar] else { return nil }
            }
        }
        return v
    }()
    public static var operators: [OperatorDefinition] { definitions?.operators ?? [] }
    public static var delimiters: [DelimiterDefinition] { definitions?.delimiters ?? [] }
    public static var fixedCommands: [FixedDelimiterCommand] { definitions?.fixedCommands ?? [] }
    public static var glyphRecipes: [OperatorGlyphRecipe] { definitions?.glyphRecipes ?? [] }
    public static func operatorDefinition(id: String) -> OperatorDefinition? { operators.first { $0.id.utf8.elementsEqual(id.utf8) } }
    public static func delimiterDefinition(id: String) -> DelimiterDefinition? { delimiters.first { $0.id.utf8.elementsEqual(id.utf8) } }
    public static func fixedCommand(_ input: String) -> FixedDelimiterCommand? { fixedCommands.first { $0.spelling == input } }
    public static func glyphRecipe(id: String) -> OperatorGlyphRecipe? { glyphRecipes.first { $0.id == id } }
    public static func nameGlyph(key: OperatorNameGlyphKey) -> OperatorGlyphRecipe? {
        let values = glyphRecipes.filter { $0.nameKey == key }
        return values.count == 1 ? values.first : nil
    }

    static func validate(_ draft: NotationDraft, budgets: EngineBudgets) throws {
        let byID = Dictionary(uniqueKeysWithValues: draft.nodes.map { ($0.id, $0) })
        for node in draft.nodes {
            if let op = node.operatorIntent {
                guard let definition = op.definition, op.controls.count <= budgets.tokens else { throw ContractError.invalid("Unknown or unbounded operator intent") }
                switch node.kind {
                case .largeOperator(let id, let text, _):
                    guard id == definition.id, text == definition.logicalText, definition.kind != .operatorNameBody && definition.kind != .mathopBody else { throw ContractError.invalid("Operator label/body mismatch") }
                case .row, .group:
                    guard definition.kind != .symbol else { throw ContractError.invalid("Symbol operator has a body") }
                default: throw ContractError.invalid("Operator intent requires an operator or rooted body")
                }
                var last: SourceSpan?
                for control in op.controls {
                    guard let source = ([draft.sources.primary] + draft.sources.definitions).first(where: { $0.key == control.span.source }) else { throw ContractError.invalid("Missing limit-control source") }
                    let text = try source.slice(control.span)
                    if let id = control.definitionID {
                        guard id == definition.id, id == "\\plim", control.kind == .limits,
                              definition.expansion?.contains("\\limits") == true, text == definition.input else { throw ContractError.invalid("Unauthenticated finite limit control") }
                    } else {
                        guard text == "\\" + control.kind.rawValue else { throw ContractError.invalid("Limit control lost authored bytes") }
                    }
                    if let last { guard last.source == control.span.source, last.end <= control.span.start else { throw ContractError.invalid("Reordered limit controls") } }
                    last = control.span
                }
            }
            if let delimiter = node.delimiterIntent {
                guard let d = delimiter.definition, case .atom(let text, .symbol, let atomClass, _) = node.kind,
                      text == (d.logicalText.isEmpty ? "." : d.logicalText), atomClass == delimiter.atomClass,
                      node.fontRecipe == nil, node.operatorIntent == nil else { throw ContractError.invalid("Delimiter logical/physical intent mismatch") }
                switch delimiter.size {
                case .fixed(let command, let size):
                    guard delimiter.side == .fixed, let c = fixedCommand(command), c.size == size,
                          c.atomClass == atomClass else { throw ContractError.invalid("Invalid fixed delimiter size/class") }
                case .automatic(let owner, _):
                    guard delimiter.side != .fixed, byID[owner]?.fenceIntent != nil else { throw ContractError.invalid("Missing automatic delimiter owner") }
                }
            }
            if let fence = node.fenceIntent {
                guard case .row(let children) = node.kind, children == [fence.left, fence.body, fence.right],
                      byID[fence.left]?.delimiterIntent?.side == .left, byID[fence.right]?.delimiterIntent?.side == .right,
                      node.operatorIntent == nil else { throw ContractError.invalid("Fence lost its ordered endpoint/body tree") }
            }
            if node.glueIntent != nil {
                guard case .row(let ids) = node.kind, ids.isEmpty, node.fenceIntent == nil,
                      node.operatorIntent == nil else { throw ContractError.invalid("Glue requires an empty typed row") }
            }
        }
        var stack: [(NodeID, NodeID?, NodeID?)] = [(draft.root, nil, nil)]
        while let (id, fenceOwner, nameOwner) = stack.popLast(), let node = byID[id] {
            if let intent = node.delimiterIntent, case .automatic(let owner, _) = intent.size {
                guard owner == fenceOwner else { throw ContractError.invalid("Delimiter crossed its nearest fence owner") }
                if intent.side == .left { guard byID[owner]?.fenceIntent?.left == id else { throw ContractError.invalid("Detached left delimiter") } }
                if intent.side == .right { guard byID[owner]?.fenceIntent?.right == id else { throw ContractError.invalid("Detached right delimiter") } }
            }
            if let name = node.operatorNameAtom {
                guard name.owner == nameOwner, let owner = byID[name.owner]?.operatorIntent?.definition,
                      owner.kind == .operatorNameBody || owner.kind == .builtInName,
                      case .atom(let sourceText, _, .ordinary, _) = node.kind,
                      sourceText.utf8.elementsEqual(name.sourceText.utf8) else { throw ContractError.invalid("Detached or mismatched operator-name normalization") }
                let normalized = owner.kind == .operatorNameBody
                    ? name.sourceText.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "∗", with: "*") : name.sourceText
                guard normalized == name.normalizedText, !normalized.isEmpty,
                      let recipe = glyphRecipe(id: name.glyphRecipeID),
                      recipe.nameKey?.sourceText == name.sourceText, recipe.nameKey?.normalizedText == normalized,
                      normalized.unicodeScalars.count == 1, normalized.unicodeScalars.first?.value == recipe.physicalScalar else {
                    throw ContractError.invalid("Unsupported or unauthenticated operator-name substitution")
                }
            }
            let tableBoundary: Bool
            if case .table = node.kind { tableBoundary = true } else { tableBoundary = false }
            let nextFence = tableBoundary ? nil : (node.fenceIntent == nil ? fenceOwner : id)
            let kind = node.operatorIntent?.definition?.kind
            let nextName = tableBoundary ? nil : (kind == .operatorNameBody || kind == .builtInName ? id : nameOwner)
            for child in node.kind.children { stack.append((child, nextFence, nextName)) }
        }
    }
}
