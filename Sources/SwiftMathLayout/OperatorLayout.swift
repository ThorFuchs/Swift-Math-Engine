import SwiftMathModel
import SwiftMathFontData

/// Source scope and physical face are independent. In particular, explicit
/// textItalic keeps builtin labels physically Main-Regular.
struct BuiltinNameScope {
    let alphabet: MathAlphabet?
    var face: KaTeXFontFace { alphabet == .boldSymbol ? .mainBold : .mainRegular }
}

/// Only E's explicit profile/context v2 selects the corrected policy.
/// Admitted layout v7 keeps its original effective correction.
enum BuiltinNameCorrectionPolicy { case frozenV7, explicitTextItalic }

// New explicit schema5 context only. Historical sum/font policies are unchanged.
extension Worker {
    func selectedGlyph(_ recipe: OperatorGlyphRecipe, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        guard metrics.operatorGlyphRecipe(id: recipe.id) == recipe,
              let metric = metrics.operatorCharacter(recipeID: recipe.id) else {
            throw unsupported(node, "Operator glyph recipe is outside the selected closure")
        }
        let face = KaTeXFace(fontFace: recipe.physicalFace)
        guard let prepared = metrics.glyph(recipe.physicalScalar, face: face) else {
            throw unsupported(node, "Operator glyph is not physically prepared")
        }
        var box = Box()
        box.width = (metric.advance + metric.italic) * em
        box.height = metric.height * em; box.depth = metric.depth * em
        box.italic = metric.italic * em; box.atom = atom; box.isSymbol = true
        if prepared.inkWidth > 0 && prepared.inkHeight > 0 {
            box.ink = .init(minX: prepared.inkX * em, minY: prepared.inkY * em,
                maxX: (prepared.inkX + prepared.inkWidth) * em, maxY: (prepared.inkY + prepared.inkHeight) * em)
        }
        box.primitives = [.glyph(face, prepared.glyph, em, 0, 0, node.id)]
        return box
    }

    func operatorGlyph(_ scalar: UInt32, face: KaTeXFontFace, em: Double, atom: AtomClass, node: NotationNode) throws -> Box {
        // Exact admitted tuple, no command spelling, arbitrary fallback or PUA inference.
        guard let recipe = metrics.operatorGlyphRecipe(face: face, scalar: scalar) else {
            throw unsupported(node, "Missing or ambiguous selected operator/delimiter glyph tuple: \(face.rawValue)/\(scalar)")
        }
        return try selectedGlyph(recipe, em: em, atom: atom, node: node)
    }

    func symbolOperator(_ intent: OperatorIntent, style: Style, node: NotationNode, nameScope: BuiltinNameScope) throws -> Box {
        if intent.definition?.kind == .builtInName {
            return try builtinName(intent, style: style, node: node, scope: nameScope,
                correction: .explicitTextItalic)
        }
        guard metrics.operatorSelection?.operatorIDs.contains(intent.definitionID) == true,
              let definition = intent.definition, definition.kind == .symbol,
              definition.logicalText.unicodeScalars.count == 1, let scalar = definition.logicalText.unicodeScalars.first?.value else {
            throw unsupported(node, "Unselected or non-symbol operator")
        }
        let large = style.level == 0 && definition.growsInDisplay
        let em = nominal * style.multiplier
        let physical: UInt32 = scalar == 0x222f ? 0x222c : (scalar == 0x2230 ? 0x222d : scalar)
        var box = try operatorGlyph(physical, face: large ? .size2 : .size1, em: em, atom: .operator, node: node)
        if scalar == 0x222f || scalar == 0x2230 {
            let triple = scalar == 0x2230
            let shape: OperatorPathShape = triple ? (large ? .oiiintSize2 : .oiiintSize1) : (large ? .oiintSize2 : .oiintSize1)
            let width = (triple ? (large ? 1.98 : 1.304) : (large ? 1.472 : 0.957)) * em
            let height = (large ? 0.659 : 0.499) * em
            // Pinned static SVG has baseline at its lower edge and a +.08em
            // downward shift in display. Center against the physical base box.
            let x = (box.width - width) / 2
            let top = height - (large ? 0.08 * em : 0)
            box.primitives.append(.operatorPath(shape, 0, em, x, top, node.id))
            let ink = OperatorGeometry.ink(shape: shape, em: em, x: x, top: top)
            box.ink = box.ink.map { $0.union(ink) } ?? ink
            box.height = max(box.height, top); box.depth = max(box.depth, height - top)
        }
        return shiftedOperator(box, style: style)
    }

    /// Closed semantic labels are authenticated Model data, not authored source.
    /// The only physical scope exception is the pin's mathsym boldSymbol rule.
    /// No general text shaping, command parsing or system font lookup occurs.
    func builtinName(_ intent: OperatorIntent, style: Style, node: NotationNode, scope: BuiltinNameScope,
                     correction: BuiltinNameCorrectionPolicy) throws -> Box {
        let face = scope.face
        guard metrics.operatorSelection?.operatorIDs.contains(intent.definitionID) == true,
              let definition = intent.definition, definition.kind == .builtInName,
              [.mainRegular,.mainBold].contains(face), !definition.logicalText.isEmpty else {
            throw unsupported(node, "Unselected finite built-in operator name")
        }
        var result = Box(); result.atom = .operator
        for scalar in definition.logicalText.unicodeScalars {
            let text = String(scalar)
            guard let recipe = OperatorDelimiterContract.nameGlyph(key: .init(sourceText: text, normalizedText: text, face: face)) else {
                throw unsupported(node, "No exact selected glyph for finite built-in label")
            }
            var glyph = try selectedGlyph(recipe, em: nominal * style.multiplier, atom: .ordinary, node: node)
            if correction == .explicitTextItalic && scope.alphabet == .textItalic {
                // Pinned buildCommon.makeSymbol suppresses only effective IC
                // under options.font=mathit. Raw metrics and physical ink stay.
                glyph.width -= glyph.italic
                glyph.italic = 0
            }
            result.add(glyph, x: result.width, y: 0); result.width += glyph.width
        }
        return result
    }

    func sealOperator(_ value: Box, intent: OperatorIntent, style: Style, node: NotationNode) throws -> Box {
        guard metrics.operatorSelection?.operatorIDs.contains(intent.definitionID) == true,
              let definition = intent.definition else { throw unsupported(node, "Unselected rooted operator body") }
        var result = value
        result.isClasslessMiddle = false
        result.fragments = nil; result.correctionFamily = nil; result.followingFamily = nil
        result.atom = .operator
        if definition.kind == .mathopBody && result.isSymbol { return shiftedOperator(result, style: style) }
        result.italic = 0; result.isSymbol = false
        return result
    }

    /// Independent TeX showbox controls establish promotion through single-char
    /// groups (including nested groups). Preserve every source/node in the document;
    /// only the operator's effective box takes the actual character's metrics.
    func mathopCharacter(_ node: NotationNode, nodes: [NodeID: NotationNode], boxes: [NodeID: Box]) -> Box? {
        guard node.operatorIntent?.definition?.kind == .mathopBody,
              node.kind.children.count == 1, var current = node.kind.children.first else { return nil }
        for _ in 0..<128 {
            guard let child = nodes[current], child.operatorIntent == nil, child.atomClassOverride == nil else { return nil }
            switch child.kind {
            case .atom: return boxes[current]?.isSymbol == true ? boxes[current] : nil
            case .group(let id): current = id
            case .row(let ids): guard ids.count == 1, let id = ids.first else { return nil }; current = id
            default: return nil
            }
        }
        return nil
    }

    func shiftedOperator(_ value: Box, style: Style) -> Box {
        let y = style.parameters.axis * nominal * style.multiplier - (value.height - value.depth) / 2
        var result = Box(); result.width = value.width; result.atom = .operator; result.italic = value.italic
        result.add(value, x: 0, y: y)
        // op.ts shifts the symbol with CSS position:relative, which moves the
        // glyph but not the box: height and depth stay the unshifted ones.
        result.height = value.height; result.depth = value.depth
        result.operatorShift = y
        return result
    }

    func typedOperator(_ node: NotationNode, nodes: [NodeID: NotationNode]) -> OperatorIntent? {
        var current = node
        for _ in 0..<128 {
            if let intent = current.operatorIntent { return intent }
            guard case .row(let ids) = current.kind, current.atomClassOverride == nil,
                  ids.count == 1, let id = ids.first, let next = nodes[id] else { return nil }
            current = next
        }
        return nil
    }

    /// mclass.ts \overset, \underset and \stackrel: op.ts limits over the
    /// base, which \stackrel centres on the axis when it is a single symbol.
    func stackedScript(_ node: NotationNode, _ stacked: StackedScript, base baseID: NodeID, lower: Box?, upper: Box?,
                       style: Style, nodes: [NodeID: NotationNode], boxes: [NodeID: Box]) throws -> Box {
        guard var base = boxes[baseID] else { throw ContractError.invalid("Missing stacked base layout") }
        var symbol: Box?
        var current = baseID
        for _ in 0..<128 {
            guard let child = nodes[current], child.operatorIntent == nil, child.atomClassOverride == nil else { break }
            switch child.kind {
            case .atom: symbol = boxes[current]?.isSymbol == true ? boxes[current] : nil
            case .group(let id): current = id; continue
            case .row(let ids) where ids.count == 1: current = ids[0]; continue
            default: break
            }
            break
        }
        if stacked.shiftsSymbolBase, let symbol {
            base = shiftedOperator(symbol, style: style)
        } else {
            // mclass.ts wraps the base in a span, whose extent is never negative.
            base.italic = 0; base.height = max(0, base.height); base.depth = max(0, base.depth)
        }
        base.fragments = nil; base.isSymbol = false; base.correctionFamily = nil; base.followingFamily = nil
        return operatorLimits(base: base, lower: lower, upper: upper, style: style)
    }

    func operatorLimits(base unshifted: Box, lower: Box?, upper: Box?, style: Style) -> Box {
        let em = nominal * style.multiplier
        // assembleSupSub places limits against the shifted symbol.
        var base = unshifted
        base.height += base.operatorShift; base.depth -= base.operatorShift; base.operatorShift = 0
        let width = max(base.width, lower?.width ?? 0, upper?.width ?? 0)
        var box = Box(); box.width = width; box.atom = .operator
        box.add(base, x: (width - base.width) / 2, y: 0)
        if let upper {
            let gap = max(0.111 * em, 0.2 * em - upper.depth)
            box.add(upper, x: (width - upper.width + base.italic) / 2, y: base.height + gap + upper.depth)
            box.height += style.parameters.bigOp5 * em
        }
        if let lower {
            let gap = max(0.166 * em, style.parameters.bigOp4 * em - lower.height)
            box.add(lower, x: (width - lower.width - base.italic) / 2, y: -base.depth - gap - lower.height)
            box.depth += style.parameters.bigOp5 * em
        }
        return box
    }
}

extension KaTeXLayout {
    /// Exact source recipes of the pinned non-ASCII ordinary delimiters (KaTeX `symbols.ts`,
    /// Main-Regular). A lone `\lceil` is an ordinary open atom, not a sized delimiter.
    static let ordinaryDelimiterRecipes: [String: (scalar: UInt32, atom: AtomClass)] = [
        "symbol:a17-ordinary-delimiter-316e91d8c0b468a8": (0x230A, .open),  // \lfloor
        "symbol:a17-ordinary-delimiter-452acf9313788e80": (0x230B, .close), // \rfloor
        "symbol:a17-ordinary-delimiter-707c81367e475ee1": (0x230A, .open),  // U+230A
        "symbol:a17-ordinary-delimiter-4fb6624e2ae8b407": (0x230B, .close), // U+230B
        "symbol:a17-ordinary-delimiter-abd805d5765e70d2": (0x2308, .open),  // \lceil
        "symbol:a17-ordinary-delimiter-87db0642ef898b44": (0x2309, .close), // \rceil
        "symbol:a17-ordinary-delimiter-980d4dedf261b0e2": (0x2308, .open),  // U+2308
        "symbol:a17-ordinary-delimiter-c5b2c9e7fd7dba73": (0x2309, .close), // U+2309
        "symbol:a17-ordinary-delimiter-437de0b3cc0e5a5f": (0x27E8, .open),  // \langle
        "symbol:a17-ordinary-delimiter-1f80fa4f229b632b": (0x27E8, .open),  // U+27E8
        "symbol:a17-ordinary-delimiter-7b52d298f1764e49": (0x27E9, .close), // \rangle
        "symbol:a17-ordinary-delimiter-f7cc043ee779acf0": (0x27E9, .close), // U+27E9
        "symbol:a17-ordinary-delimiter-1633dfbf62528f10": (0x2223, .open),  // \lvert
        "symbol:a17-ordinary-delimiter-226626f51f7539ed": (0x2223, .close), // \rvert
        "symbol:a17-ordinary-delimiter-25d467671d09a670": (0x2225, .open),  // \lVert
        "symbol:a17-ordinary-delimiter-61f9609b70de73a0": (0x2225, .close), // \rVert
        "symbol:a17-ordinary-delimiter-ac09819ae6166977": (0x27EE, .open),  // \lgroup
        "symbol:a17-ordinary-delimiter-ae2d255a419bcd7f": (0x27EF, .close), // \rgroup
        "symbol:a17-ordinary-delimiter-8b2ba8a655a74630": (0x27EE, .open),  // U+27EE
        "symbol:a17-ordinary-delimiter-daaf53cbe0c63969": (0x27EF, .close), // U+27EF
        "symbol:a17-ordinary-delimiter-72c2e0741752dca1": (0x23B0, .open),  // \lmoustache
        "symbol:a17-ordinary-delimiter-37cfdca225b2f044": (0x23B1, .close), // \rmoustache
        "symbol:a17-ordinary-delimiter-8f46a69e2c375768": (0x23B0, .open),  // U+23B0
        "symbol:a17-ordinary-delimiter-6cc9ffb7c82ec695": (0x23B1, .close), // U+23B1
    ]
}
