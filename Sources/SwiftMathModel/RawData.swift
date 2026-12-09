import Foundation

package enum RawDataArgumentKind: String, Codable, Hashable, Sendable { case raw, original }
package enum RawDataCommand: String, Codable, Hashable, Sendable {
    case htmlData
    package var spelling: String { "\\htmlData" }
}

/// A dedicated raw-first/math-second declaration. It is not two math arguments.
package struct RawDataPilotDeclaration: Codable, Hashable, Sendable {
    package let revision, command: String
    package let argumentKinds: [RawDataArgumentKind]
    package let literalPolicy: String
    package let strict: Bool
    package let trustPolicy, annotationEncoding, wrapper, metadataCaps, EOFPolicy: String
}

package enum RawDataContract {
    package static let revision = "W23.htmlData-literal.v1"
    package static let registrySchemaVersion = 10
    package static let registryRevision = "E23.htmlData-literal.v1"
    package static let registrySHA256 = "c414011405df2600368ca0757d1e9ba864dc85e0621405a5f3e19aa6fc8be229"
    package static let sourceProfile = SourceProfile.katex0191RawDataLiteralV1
    package static let compilerProducer = "W23.B.TeX.htmlData-literal.v1"
    package static let wrapperRecipeID = "W23.raw-data.htmlData.literal.v1"
    package static let annotationEncoding = "application/vnd.rhoe.raw-data+json;version=1"
    package static var sourceRegistry: RegistryIdentity {
        get throws { try .init(revision: registryRevision, digest: SHA256Digest(registrySHA256)) }
    }
    package static let declaration = RawDataPilotDeclaration(revision: revision, command: "\\htmlData",
        argumentKinds: [.raw, .original], literalPolicy: "W23.literal-raw.no-expand.v1", strict: false,
        trustPolicy: "fixed-htmlData-only", annotationEncoding: annotationEncoding,
        wrapper: "transparent-one-body-row", metadataCaps: "sourceBytes/tokens/expansionSteps",
        EOFPolicy: "unterminated-leading-comment-unsupported")

    /// DOM XML-NameChar surface after the fixed data- prefix. This is a bounded
    /// literal pilot, not a caller-controlled trust callback or HTML application.
    package static func admitsAttributeName(_ name: String) -> Bool {
        guard name.hasPrefix("data-") else { return false }
        return name.unicodeScalars.allSatisfy { s in
            let c = s.value
            return c == 0x3A || c == 0x5F || c == 0x2D || c == 0x2E || c == 0xB7
                || (0x30...0x39).contains(c) || (0x41...0x5A).contains(c) || (0x61...0x7A).contains(c)
                || (0xC0...0xD6).contains(c) || (0xD8...0xF6).contains(c) || (0xF8...0x2FF).contains(c)
                || (0x300...0x37D).contains(c) || (0x37F...0x1FFF).contains(c)
                || (0x200C...0x200D).contains(c) || (0x203F...0x2040).contains(c)
                || (0x2070...0x218F).contains(c) || (0x2C00...0x2FEF).contains(c)
                || (0x3001...0xD7FF).contains(c) || (0xF900...0xFDCF).contains(c)
                || (0xFDF0...0xFFFD).contains(c) || (0x10000...0xEFFFF).contains(c)
        }
    }

    /// Structural/provenance/work admission. B alone scans and normalizes the
    /// original raw tokens and recomputes their ordered last-value-wins pairs.
    static func validate(_ draft: NotationDraft, budgets: EngineBudgets) throws {
        let annotated = draft.nodes.filter { $0.rawDataAnnotation != nil }
        let claimsPilot = draft.sources.primary.profile == sourceProfile
            || draft.registry.revision == registryRevision || !annotated.isEmpty
        guard claimsPilot else { return }
        guard draft.registry == (try sourceRegistry), draft.sources.primary.profile == sourceProfile,
              draft.producer == .compatibilityCompiler(revision: compilerProducer),
              draft.atomContractRevision == FeatureContract.revision else {
            throw ContractError.invalid("Raw data requires the exact literal pilot source/registry/producer")
        }
        var byID: [NodeID: NotationNode] = [:]
        for node in draft.nodes {
            guard byID.updateValue(node, forKey: node.id) == nil else { throw ContractError.invalid("Duplicate raw body owner") }
        }
        var bytes = 0, spansAndPairs = 0
        guard annotated.count <= budgets.expansionSteps else { throw ContractError.limitExceeded("raw annotation records") }
        for node in annotated {
            guard let record = node.rawDataAnnotation, case .row(let children) = node.kind,
                  children.count == 1, let body = byID[children[0]],
                  node.origin.recipeID == wrapperRecipeID, node.compatibilityFace == nil, node.coreText == nil,
                  node.fontScope == nil, node.fontRecipe == nil, node.mathStyle == nil, node.atomClassOverride == nil,
                  node.operatorIntent == nil, node.delimiterIntent == nil, node.fenceIntent == nil,
                  node.operatorNameAtom == nil, node.glueIntent == nil, node.spaceIntent == nil,
                  node.decorationIntent == nil, node.generalizedFractionIntent == nil else {
                throw ContractError.invalid("Raw annotation requires its transparent one-body row and no conflicting metadata")
            }
            let source = draft.sources.primary
            for span in [record.invocation, record.rawArgument, record.rawContent] {
                try source.validate(span)
                guard span.source == source.key, node.origin.spans.contains(where: {
                    $0.source == source.key && $0.start <= span.start && $0.end >= span.end
                }) else { throw ContractError.invalid("Raw annotation is outside its original owner") }
            }
            guard try source.slice(record.invocation).utf8.elementsEqual(record.command.spelling.utf8),
                  record.invocation.end <= record.rawArgument.start,
                  record.rawArgument.end > record.rawArgument.start,
                  record.rawArgument.start <= record.rawContent.start,
                  record.rawContent.end <= record.rawArgument.end,
                  !body.origin.spans.isEmpty,
                  body.origin.spans.allSatisfy({ span in
                      span.source == source.key && span.start >= record.rawArgument.end
                          && node.origin.spans.contains(where: { $0.source == source.key
                              && $0.start <= span.start && $0.end >= span.end })
                  }) else {
                throw ContractError.invalid("Raw invocation/argument/content/body provenance mismatch")
            }
            guard 3 <= budgets.tokens - spansAndPairs else { throw ContractError.limitExceeded("raw metadata spans") }
            spansAndPairs += 3
            guard record.attributes.count <= budgets.tokens - spansAndPairs else { throw ContractError.limitExceeded("raw metadata pairs") }
            spansAndPairs += record.attributes.count
            var keys = Set<Data>()
            for text in [record.value] + record.attributes.flatMap({ [$0.name, $0.value] }) {
                guard text.utf8.count <= budgets.sourceBytes - bytes else { throw ContractError.limitExceeded("raw retained metadata bytes") }
                bytes += text.utf8.count
            }
            for attribute in record.attributes {
                guard admitsAttributeName(attribute.name), keys.insert(Data(attribute.name.utf8)).inserted else {
                    throw ContractError.invalid("Invalid or duplicate byte-exact raw data output name")
                }
            }
        }
    }
}

package struct RawDataAttribute: Codable, Hashable, Sendable {
    package let name, value: String
    package init(name: String, value: String) throws {
        guard RawDataContract.admitsAttributeName(name) else { throw ContractError.invalid("Raw data name is outside the literal DOM-name surface") }
        self.name = name; self.value = value
    }
    private enum CodingKeys: String, CodingKey { case name, value }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(name: c.decode(String.self, forKey: .name), value: c.decode(String.self, forKey: .value))
    }
    package static func == (a: Self, b: Self) -> Bool {
        a.name.utf8.elementsEqual(b.name.utf8) && a.value.utf8.elementsEqual(b.value.utf8)
    }
    package func hash(into h: inout Hasher) { h.combine(Data(name.utf8)); h.combine(Data(value.utf8)) }
}

package struct RawDataAnnotation: Codable, Hashable, Sendable {
    package let command: RawDataCommand
    package let invocation, rawArgument, rawContent: SourceSpan
    package let value: String
    package let attributes: [RawDataAttribute]
    package init(command: RawDataCommand = .htmlData, invocation: SourceSpan, rawArgument: SourceSpan,
                rawContent: SourceSpan, value: String, attributes: [RawDataAttribute]) {
        self.command = command; self.invocation = invocation; self.rawArgument = rawArgument
        self.rawContent = rawContent; self.value = value; self.attributes = attributes
    }
    package static func == (a: Self, b: Self) -> Bool {
        a.command == b.command && a.invocation == b.invocation && a.rawArgument == b.rawArgument
            && a.rawContent == b.rawContent && a.value.utf8.elementsEqual(b.value.utf8) && a.attributes == b.attributes
    }
    package func hash(into h: inout Hasher) {
        h.combine(command); h.combine(invocation); h.combine(rawArgument); h.combine(rawContent)
        h.combine(Data(value.utf8)); h.combine(attributes)
    }
}
