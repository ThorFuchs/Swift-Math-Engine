import SwiftMathModel

/// Logical lowering shared by the additive OpenType projection. This is not a
/// registry/profile admission gate: the public projector must first authenticate
/// its source selection and retain the original validated notation document.
/// No compatibility glyph encoding, physical font or cmap participates here.
enum OpenTypeLogicalScalars {
    static func atom(_ node: NotationNode, remaining: inout Int) throws -> [UInt32] {
        guard case .atom(let physical, let role, _, let variant) = node.kind else {
            throw failure(node, "Logical atom lowering requires an original atom")
        }
        guard role != .text || node.operatorNameAtom != nil else {
            throw failure(node, "General text requires its own admitted whitespace/IR contract")
        }
        // A selected font recipe already encodes mathematical-alphabet meaning,
        // including BMP companions and intrinsic wide literals. Applying the
        // outer variant again would erase or double-style that original meaning.
        let resolved = node.fontRecipe?.logicalText ?? node.operatorNameAtom?.normalizedText
        let original = resolved ?? node.coreText ?? physical
        let scalars = try lower(original, variant: resolved == nil ? variant : .normal,
                                node: node, remaining: remaining)
        remaining -= scalars.count
        return scalars
    }

    /// Large operators retain their definition/control/style in the original
    /// tree. This only supplies logical Unicode, never limits or display glyphs.
    static func largeOperator(_ node: NotationNode, remaining: inout Int) throws -> [UInt32] {
        guard case .largeOperator(_, let text, _) = node.kind else {
            throw failure(node, "Operator lowering requires an original large operator")
        }
        let scalars = try lower(text, variant: .normal, node: node, remaining: remaining)
        remaining -= scalars.count
        return scalars
    }

    /// Candidate lowering for a selected function-name operator. Public
    /// projection still authenticates the source/selection before using this.
    /// The label remains one operator with its original controls, not italic
    /// identifiers or a growing symbol. No structure/limits are rebuilt here.
    static func namedOperator(_ node: NotationNode, alphabet: MathAlphabet? = nil,
                              remaining: inout Int) throws -> [UInt32] {
        guard case .largeOperator(let id, let text, let limits) = node.kind,
              let definition = node.operatorIntent?.definition,
              definition.kind == .builtInName, definition.id.utf8.elementsEqual(id.utf8),
              definition.logicalText.utf8.elementsEqual(text.utf8), !definition.growsInDisplay,
              limits == (definition.defaultLimits ? .display : .never),
              node.fontRecipe == nil, node.operatorNameAtom == nil, node.delimiterIntent == nil else {
            throw failure(node, "Named operator lost its original selected definition/label")
        }
        // Pinned mathsym uses Main-Bold only for boldsymbol; other outer math
        // alphabets do not turn a function label into italic identifiers. The
        // caller supplies the actual inherited scope, never a guessed face.
        let scalars = try lower(text, variant: alphabet == .boldSymbol ? .bold : .normal,
                                node: node, remaining: remaining)
        remaining -= scalars.count
        return scalars
    }

    /// One typed leaf within a structured operator-name body. The validated
    /// document owns its nearest operator and tree; this checks the exact
    /// finite normalization recipe, without admitting general text or font
    /// lookup. A minus/asterisk substitution retains its authored source text.
    static func operatorNameAtom(_ node: NotationNode, remaining: inout Int) throws -> [UInt32] {
        guard case .atom(let text, .text, .ordinary, .normal) = node.kind,
              let intent = node.operatorNameAtom,
              text.utf8.elementsEqual(intent.sourceText.utf8),
              node.fontRecipe == nil, node.coreText == nil,
              let recipe = OperatorDelimiterContract.glyphRecipe(id: intent.glyphRecipeID),
              let key = recipe.nameKey, key.face == .mainRegular,
              key.sourceText.utf8.elementsEqual(intent.sourceText.utf8),
              key.normalizedText.utf8.elementsEqual(intent.normalizedText.utf8),
              intent.normalizedText.unicodeScalars.map(\.value) == [recipe.physicalScalar] else {
            throw failure(node, "Operator-name leaf lost its exact finite normalization recipe")
        }
        let scalars = try lower(intent.normalizedText, variant: .normal, node: node, remaining: remaining)
        remaining -= scalars.count
        return scalars
    }

    private static func lower(_ text: String, variant: MathVariant, node: NotationNode, remaining: Int) throws -> [UInt32] {
        var result: [UInt32] = []
        for scalar in text.unicodeScalars {
            guard result.count < 16_384, result.count < remaining else {
                throw OpenTypeProjectionFailure(code: .resourceExhausted, nodeID: node.id,
                    message: "Logical OpenType scalar payload budget exceeded")
            }
            let value = scalar.value
            // Reject all three Unicode private-use ranges, not only KaTeX's BMP
            // encodings. No physical substitute is a logical Unicode meaning.
            guard !(0xE000...0xF8FF).contains(value), !(0xF0000...0xFFFFD).contains(value),
                  !(0x100000...0x10FFFD).contains(value) else {
                throw failure(node, "Private-use glyph encodings are not logical OpenType input")
            }
            result.append(try styled(value, variant: variant, node: node))
        }
        guard !result.isEmpty else { throw failure(node, "Empty logical OpenType payload") }
        return result
    }

    private static func styled(_ value: UInt32, variant: MathVariant, node: NotationNode) throws -> UInt32 {
        if variant == .normal { return value }
        // Already encoded mathematical letters/BMP companions keep their exact
        // identity. Source recipes above are the authority for font wrappers.
        if (0x1D400...0x1D7FF).contains(value) || value == 0x210E { return value }
        let latinUpper: UInt32, latinLower: UInt32, greekUpper: UInt32, greekLower: UInt32
        switch variant {
        case .normal: return value
        case .italic:
            latinUpper = 0x1D434; latinLower = 0x1D44E; greekUpper = 0x1D6E2; greekLower = 0x1D6FC
        case .bold:
            latinUpper = 0x1D400; latinLower = 0x1D41A; greekUpper = 0x1D6A8; greekLower = 0x1D6C2
        case .boldItalic:
            latinUpper = 0x1D468; latinLower = 0x1D482; greekUpper = 0x1D71C; greekLower = 0x1D736
        }
        if (0x41...0x5A).contains(value) { return latinUpper + value - 0x41 }
        if (0x61...0x7A).contains(value) {
            return variant == .italic && value == 0x68 ? 0x210E : latinLower + value - 0x61
        }
        // The mathematical Greek block includes a capital theta symbol at the
        // otherwise unassigned U+03A2 offset and preserves final sigma separately.
        if (0x391...0x3A9).contains(value), value != 0x3A2 { return greekUpper + value - 0x391 }
        if (0x3B1...0x3C9).contains(value) { return greekLower + value - 0x3B1 }
        switch value {
        case 0x3F4: return greekUpper + 17 // capital theta symbol
        case 0x2207: return greekUpper + 25 // nabla
        case 0x2202: return greekLower + 25 // partial differential
        case 0x3F5: return greekLower + 26 // epsilon symbol
        case 0x3D1: return greekLower + 27 // theta symbol
        case 0x3F0: return greekLower + 28 // kappa symbol
        case 0x3D5: return greekLower + 29 // phi symbol
        case 0x3F1: return greekLower + 30 // rho symbol
        case 0x3D6: return greekLower + 31 // pi symbol
        case 0x131 where variant == .italic: return 0x1D6A4 // dotless i
        case 0x237 where variant == .italic: return 0x1D6A5 // dotless j
        case 0x30...0x39 where variant == .bold: return 0x1D7CE + value - 0x30
        default:
            // Never silently drop a requested style when Unicode has no reviewed
            // mathematical-alphabet mapping. Selected font recipes may explicitly
            // retain an unstyled logical symbol with separate physical intent.
            throw failure(node, "No finite logical mapping for this mathematical variant")
        }
    }

    private static func failure(_ node: NotationNode, _ message: String) -> OpenTypeProjectionFailure {
        .init(code: .unsupportedFeature, nodeID: node.id, message: message)
    }
}
