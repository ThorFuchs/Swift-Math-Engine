import Foundation

/// Original parsed, semantically ignored equation break. No extra row, space,
/// fabricated node or upstream warning is implied by strict-error/report-false.
package struct IgnoredDisplayBreak: Codable, Hashable, Sendable {
    package let command: SourceSpan
    package let size: FeatureLength?
    package let sizeOrigin: NotationOrigin?
    package init(command: SourceSpan, size: FeatureLength? = nil, sizeOrigin: NotationOrigin? = nil) throws {
        guard (size == nil) == (sizeOrigin == nil) else { throw ContractError.invalid("Ignored break size/origin must be paired") }
        if let size {
            guard size.value.isFinite, abs(size.value) <= AuthoringContract.maximumLengthMagnitude else {
                throw ContractError.limitExceeded("Ignored break dimension")
            }
        }
        self.command = command; self.size = size; self.sizeOrigin = sizeOrigin
    }
    private enum CodingKeys: String, CodingKey { case command, size, sizeOrigin }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(command:c.decode(SourceSpan.self,forKey:.command),
            size:c.decodeIfPresent(FeatureLength.self,forKey:.size),sizeOrigin:c.decodeIfPresent(NotationOrigin.self,forKey:.sizeOrigin))
    }
}
extension FeatureContract {
    package static let ignoredDisplayBreakPolicy = "W19.K.equation-ignored-break.strict-error-report-false.v1"
    package static var convergenceSourceRegistry: RegistryIdentity {
        get throws { try .init(revision:"E19.features-display-dotless.v1",digest:SHA256Digest("81b9f6400ac66e7426e870926dd20bc725e5bae6052f46687273115fee054972")) }
    }
}
extension TableContract {
    static func validateIgnoredDisplayBreaks(_ intent: TableIntent, draft: NotationDraft,
        budgets: EngineBudgets, spanWork: inout Int, expansionWork: inout Int) throws {
        guard !intent.ignoredDisplayBreaks.isEmpty else { return }
        guard draft.registry == (try FeatureContract.convergenceSourceRegistry), draft.mode == .display,
              intent.environment == .equationStar, let owner = intent.displayProvenance else {
            throw ContractError.invalid("Ignored breaks require explicit W19 equation source policy")
        }
        var end = owner.beginName.end
        let source = draft.sources.primary
        for record in intent.ignoredDisplayBreaks {
            guard spanWork < budgets.tokens else { throw ContractError.limitExceeded("Ignored break aggregate spans") }
            spanWork += 1
            try source.validate(record.command)
            guard record.command.source == source.key, record.command.start >= end,
                  record.command.end <= owner.endCommand.start,
                  try source.slice(record.command) == "\\\\" else {
                throw ContractError.invalid("Ignored break original command/owner/order mismatch")
            }
            end = record.command.end
            if let origin = record.sizeOrigin {
                guard origin.spans.count == 1, let span = origin.spans.first,
                      span.source == source.key, span.start >= end, span.end <= owner.endCommand.start,
                      origin.spans.count <= budgets.tokens - spanWork,
                      origin.expansions.count <= budgets.expansionSteps - expansionWork else {
                    throw ContractError.invalid("Ignored optional dimension provenance/budget mismatch")
                }
                spanWork += origin.spans.count; expansionWork += origin.expansions.count
                try draft.sources.validate(origin)
                let literal = try source.slice(span)
                guard literal.first == "[", literal.last == "]" else { throw ContractError.invalid("Ignored size must retain complete original brackets") }
                end = span.end
            }
        }
    }
}
