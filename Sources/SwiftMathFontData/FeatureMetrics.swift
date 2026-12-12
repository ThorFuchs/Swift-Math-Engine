import SwiftMathModel

/// Finite physical realization of the pinned accent.ts textord + makeOrd route.
/// This does not admit source symbols or alter the shared semantic registry.
/// Requested alphabet is explicit; default Main is the pinned bundled text route.
package enum KaTeXFeatureMetrics {
    package static let revision = "W16.C.feature-physical-recipes.v1"
    package struct Accent: Sendable {
        package let face: KaTeXFace
        package let scalar: UInt32
        package let metrics: KaTeXCharacterMetrics
    }
    package static func accent(_ kind: DecorationKind, alphabet: MathAlphabet?) throws -> Accent {
        let scalar: UInt32
        switch kind {
        case .acute: scalar = 0x2ca
        case .grave: scalar = 0x2cb
        case .ddot: scalar = 0xa8
        case .tilde: scalar = 0x7e
        case .bar: scalar = 0x2c9
        case .breve: scalar = 0x2d8
        case .check: scalar = 0x2c7
        case .hat: scalar = 0x5e
        case .dot: scalar = 0x2d9
        case .mathring: scalar = 0x2da
        case .doubleAcute: scalar = 0x2dd
        default: throw ContractError.invalid("Decoration has no finite accent glyph recipe")
        }
        let requested: KaTeXFace
        switch alphabet {
        case nil, .roman: requested = .main
        case .textItalic: requested = .mainItalic
        case .bold, .boldSymbol: requested = .mainBold // accent is textord, never mathord
        case .normal: requested = .mathItalic
        case .sansItalic: requested = .sansSerifItalic
        case .doubleStruck: requested = .ams
        case .calligraphic: requested = .caligraphic
        case .fraktur: requested = .fraktur
        case .script: requested = .script
        case .sans: requested = .sansSerif
        case .typewriter: requested = .typewriter
        }
        let face: KaTeXFace = KaTeXMetrics.character(scalar, face: requested) == nil ? .main : requested
        guard let raw = KaTeXMetrics.character(scalar, face: face),
              let physical = KaTeXMetrics.physicalAdvance(scalar, face: face),
              abs(raw.advance - physical) <= 0.0011 else {
            throw ContractError.invalid("Finite accent raw/physical mismatch")
        }
        return .init(face: face, scalar: scalar, metrics: raw)
    }
    /// accent.ts in text mode: the text accents whose glyph differs from the
    /// math accent of the same shape, all from Main-Regular (symbols.ts).
    package static func textAccent(_ command: TextAccentCommand) throws -> Accent? {
        let scalar: UInt32
        switch command {
        case .circumflex, .tilde, .cedilla, .circled: scalar = command.presentationScalar
        default: return nil
        }
        guard let raw = KaTeXMetrics.character(scalar, face: .main),
              let physical = KaTeXMetrics.physicalAdvance(scalar, face: .main),
              abs(raw.advance - physical) <= 0.0011 else {
            throw ContractError.invalid("Finite text accent raw/physical mismatch")
        }
        return .init(face: .main, scalar: scalar, metrics: raw)
    }
    package static func scalars(face: KaTeXFace) -> [UInt32] {
        let kinds: [DecorationKind] = [.acute,.grave,.ddot,.tilde,.bar,.breve,.check,.hat,.dot,.mathring,.doubleAcute]
        let alphabets: [MathAlphabet?] = [nil,.roman,.textItalic,.bold,.normal,.sansItalic,.doubleStruck,
                                         .calligraphic,.fraktur,.script,.sans,.typewriter,.boldSymbol]
        let text = TextAccentCommand.allCases.compactMap { command -> UInt32? in
            guard let recipe = try? textAccent(command), recipe.face == face else { return nil }
            return recipe.scalar
        }
        return Set(kinds.flatMap { kind in alphabets.compactMap { alphabet -> UInt32? in
            guard let recipe = try? accent(kind, alphabet: alphabet), recipe.face == face else { return nil }
            return recipe.scalar
        } } + text).sorted()
    }
    static func validateAll() throws {
        for kind: DecorationKind in [.acute,.grave,.ddot,.tilde,.bar,.breve,.check,.hat,.dot,.mathring,.doubleAcute] {
            for alphabet: MathAlphabet? in [nil,.roman,.textItalic,.bold,.normal,.sansItalic,.doubleStruck,
                                           .calligraphic,.fraktur,.script,.sans,.typewriter,.boldSymbol] {
                _ = try accent(kind, alphabet: alphabet)
            }
        }
    }
}

extension KaTeXPreparationContext {
    package func validateFeatureSelection(_ selection: FeatureSelection?, registry: RegistryIdentity?) throws {
        guard let selection, selection.tier == .stretch, selection.registry == registry,
              selection.registry == (try W24Contract.sourceRegistry) else {
            throw ContractError.invalid("W24 preparation requires its exact everyday source registry/tier")
        }
        try KaTeXFeatureMetrics.validateAll()
    }
}
