import Foundation

/// Original scanned argument ranges, not a second normalized fraction tree.
package enum FractionArgumentRole: String, Codable, Hashable, Sendable, CaseIterable {
    case leftDelimiter, rightDelimiter, thickness, style, numerator, denominator
}
package struct FractionArgumentSource: Codable, Hashable, Sendable {
    package let role: FractionArgumentRole
    package let origin: NotationOrigin
    package init(role: FractionArgumentRole, origin: NotationOrigin) { self.role = role; self.origin = origin }
}
package struct FractionSourceProvenance: Codable, Hashable, Sendable {
    package let command: SourceSpan
    package let scope: SourceSpan
    package let arguments: [FractionArgumentSource]
    package init(command: SourceSpan, scope: SourceSpan, arguments: [FractionArgumentSource]) throws {
        let order = arguments.compactMap { FractionArgumentRole.allCases.firstIndex(of: $0.role) }
        guard arguments.count <= 6, Set(arguments.map(\.role)).count == arguments.count, order == order.sorted() else {
            throw ContractError.invalid("Fraction argument roles must be finite, unique and in semantic order")
        }
        self.command = command; self.scope = scope; self.arguments = arguments
    }
    private enum CodingKeys: CodingKey { case command, scope, arguments }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(command: c.decode(SourceSpan.self, forKey: .command), scope: c.decode(SourceSpan.self, forKey: .scope),
            arguments: c.decode([FractionArgumentSource].self, forKey: .arguments))
    }
}

extension FeatureContract {
    package static var stretchDotlessSourceRegistry: RegistryIdentity {
        get throws { try .init(revision: "E18.features-stretch-dotless.v1",
            digest: SHA256Digest("913ddb25ef9441ee2ff35d200cc9e38e186009f4b8a14ea81664d0c8da7d41cc")) }
    }
    package static var stretchDotlessSourceRegistryV2: RegistryIdentity {
        get throws { try .init(revision:"E18.features-stretch-dotless.v2",digest:SHA256Digest("8db1330b7a9ac43646ee44815e1ea59df0a90c2fe65d3630ed01de55156e40cb")) }
    }
    static func validateFractionProvenance(_ fraction: GeneralizedFractionIntent, draft: NotationDraft,
        budgets: EngineBudgets, spanWork: inout Int, expansionWork: inout Int) throws {
        let selections = try [stretchDotlessSourceRegistry, TableContract.displaySourceRegistry, stretchDotlessSourceRegistryV2, TableContract.displaySourceRegistryV2, convergenceSourceRegistry]
        let common = draft.registry == (try W23Contract.sourceRegistry)
            && draft.sources.primary.profile == W23Contract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer)
        let raw = draft.registry == (try RawDataContract.sourceRegistry)
            && draft.sources.primary.profile == RawDataContract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: RawDataContract.compilerProducer)
        let everyday = draft.registry == (try W24Contract.sourceRegistry)
            && draft.sources.primary.profile == W24Contract.sourceProfile
            && draft.producer == .compatibilityCompiler(revision: W24Contract.compilerProducer)
        let selected = selections.contains(draft.registry) || common || raw || everyday
        guard let provenance = fraction.provenance else {
            guard !selected || fraction.command.isPrimary else {
                throw ContractError.invalid("Selected extended fraction needs original argument provenance")
            }
            return
        }
        guard selected else { throw ContractError.invalid("Old source selection prohibits new fraction provenance") }
        let roles: [FractionArgumentRole]
        switch fraction.command {
        case .genfrac: roles = [.leftDelimiter, .rightDelimiter, .thickness, .style, .numerator, .denominator]
        case .above: roles = [.thickness, .numerator, .denominator]
        default: roles = [.numerator, .denominator]
        }
        guard provenance.arguments.map(\.role) == roles else { throw ContractError.invalid("Fraction scanned argument roles differ from command") }
        func contains(_ outer: SourceSpan, _ inner: SourceSpan) -> Bool {
            outer.source == inner.source && outer.start <= inner.start && outer.end >= inner.end
        }
        guard let source = ([draft.sources.primary] + draft.sources.definitions).first(where: { $0.key == provenance.command.source }),
              contains(provenance.scope, provenance.command),
              try source.slice(provenance.command).utf8.elementsEqual(fraction.command.command.utf8) else {
            throw ContractError.invalid("Fraction command bytes or current expression scope differ")
        }
        try source.validate(provenance.scope)
        guard spanWork <= budgets.tokens - 2 else { throw ContractError.limitExceeded("Fraction provenance aggregate spans") }
        spanWork += 2
        for argument in provenance.arguments {
            let origin = argument.origin
            guard origin.spans.allSatisfy({ contains(provenance.scope, $0) }) else {
                throw ContractError.invalid("Fraction argument lies outside its current expression scope")
            }
            guard origin.spans.count <= budgets.tokens - spanWork,
                  origin.expansions.count <= budgets.expansionSteps - expansionWork else {
                throw ContractError.limitExceeded("Fraction argument provenance aggregate work")
            }
            spanWork += origin.spans.count; expansionWork += origin.expansions.count
            try draft.sources.validate(origin)
        }
    }
}
