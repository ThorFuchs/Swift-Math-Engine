import Foundation

package enum CompilationAvailability: Codable, Hashable, Sendable {
    case unavailable([Diagnostic])
    case completed(CompileOutcome)
}

package struct ResourcePreparationRequest: Codable, Hashable, Sendable {
    package let profile: LayoutProfile
    package let resources: FontClosure
    package init(profile: LayoutProfile, resources: FontClosure) {
        self.profile = profile; self.resources = resources
    }
}

/// Portable preparation receipt. C retains its actual metric tables/native handles;
/// this receipt alone is not a font-table or layout implementation.
package struct PreparedMathResources: Codable, Hashable, Sendable {
    package let request: ResourcePreparationRequest
    package let providerRevision: String
    package init(request: ResourcePreparationRequest, providerRevision: String) throws {
        guard !providerRevision.isEmpty else { throw ContractError.invalid("Empty preparation provider revision") }
        self.request = request; self.providerRevision = providerRevision
    }
    private enum CodingKeys: String, CodingKey { case request, providerRevision }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(request: c.decode(ResourcePreparationRequest.self, forKey: .request),
                      providerRevision: c.decode(String.self, forKey: .providerRevision))
    }
}
package enum ResourcePreparationOutcome: Codable, Hashable, Sendable {
    case unavailable([Diagnostic])
    case prepared(PreparedMathResources)
    case unsupported([Diagnostic])
    case failed([Diagnostic])
}

// Synchronous narrow injection seams. No Sendable/actor claim for a native provider owner.
package protocol CompatibilityCompiling {
    func compile(_ request: CompileRequest) throws -> CompileOutcome
}
package protocol MathResourcePreparing {
    func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome
}
package protocol MathLayingOut {
    func layout(_ request: LayoutRequest) throws -> NativeOutcome
}
package protocol CoreExporting {
    func export(_ notation: ValidatedNotationDocument, target: CoreTarget) throws -> CoreExportOutcome
}
