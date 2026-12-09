import Foundation
import SwiftMathDigest
import SwiftMathModel

/// Schema2 inspection envelope. Engine requests/results retain their shared types.
/// This contains no font owner, parser, layout or automatic comparison implementation.
package enum NativeEvidenceDigest {
    package static func bytes(_ data: Data) -> String {
        Digest.hex(Digest.sha256(data))
    }
    package static func value<T: Encodable>(_ value: T) throws -> String {
        bytes(try InspectionEncoding.encode(value))
    }
}

package struct NativeFontUseEvidence: Codable, Hashable, Sendable {
    package let resource: FontResource
    package let pointSize: DrawingPoints
    package let providerRevision: String
    package init(resource: FontResource, pointSize: DrawingPoints, providerRevision: String) {
        self.resource = resource; self.pointSize = pointSize; self.providerRevision = providerRevision
    }
}
package struct NativeArtifactEvidence: Codable, Hashable, Sendable {
    package let sha256: String
    package let byteCount: Int
    package let displayListSHA256: String
    package let rendererRevision: String
    package let fontUses: [NativeFontUseEvidence]
    package init(sha256: String, byteCount: Int, displayListSHA256: String,
                rendererRevision: String, fontUses: [NativeFontUseEvidence]) {
        self.sha256 = sha256; self.byteCount = byteCount; self.displayListSHA256 = displayListSHA256
        self.rendererRevision = rendererRevision; self.fontUses = fontUses
    }
}
package enum NativeDrawingEvidence: Codable, Hashable, Sendable {
    case notRun
    case failed([Diagnostic])
    case drawn(NativeArtifactEvidence)
}

package struct NativeExecutionEvidence: Codable, Hashable, Sendable {
    package let token: RequestToken
    package let request: CompileRequest
    package let compilation: CompilationAvailability
    /// nil is precisely notRun, never an implicit success.
    package let preparation: ResourcePreparationOutcome?
    package let layout: NativeOutcome?
    package let drawing: NativeDrawingEvidence
    package let cleanupDiagnostics: [Diagnostic]

    package init(token: RequestToken, request: CompileRequest, compilation: CompilationAvailability,
                preparation: ResourcePreparationOutcome? = nil, layout: NativeOutcome? = nil,
                drawing: NativeDrawingEvidence = .notRun, cleanupDiagnostics: [Diagnostic] = []) throws {
        self.token = token; self.request = request; self.compilation = compilation
        self.preparation = preparation; self.layout = layout; self.drawing = drawing
        self.cleanupDiagnostics = cleanupDiagnostics
        try validate()
    }
    package func validate() throws {
        let compile: CompileOutcome
        switch compilation {
        case .completed(let result):
            if case .rejected(let diagnostics) = result { try errors(diagnostics) }
            guard result != .notRun else { throw ContractError.invalid("Pending compilation is not native completion") }
            compile = result
        case .unavailable(let diagnostics):
            try errors(diagnostics); compile = .notRun
        }
        _ = try EngineObservation(token: token, request: request, compile: compile,
            native: layout ?? .notImplemented, core: nil, comparison: .notRun)
        if case .compiled = compile {} else {
            guard preparation == nil, layout == nil, drawing == .notRun else {
                throw ContractError.invalid("Native stages without successful source compilation")
            }
            return
        }
        guard let preparation else {
            throw ContractError.invalid("Compiled native request lacks preparation outcome")
        }
        switch preparation {
        case .prepared(let receipt):
            guard !receipt.providerRevision.isEmpty, let layout else {
                throw ContractError.invalid("Prepared native request lacks layout outcome")
            }
            switch layout {
            case .notImplemented: throw ContractError.invalid("Enabled native route returned placeholder layout")
            case .laidOut(let result):
                guard result.request.profile == receipt.request.profile,
                      result.request.resources == receipt.request.resources,
                      case .layoutEngine = result.displayList.producer else {
                    throw ContractError.invalid("Layout does not match real preparation/producer")
                }
                switch drawing {
                case .notRun: throw ContractError.invalid("Laid-out native request lacks drawing completion")
                case .failed(let diagnostics): try errors(diagnostics)
                case .drawn(let artifact):
                    _ = try SHA256Digest(artifact.sha256); _ = try SHA256Digest(artifact.displayListSHA256)
                    guard artifact.byteCount > 0, !artifact.rendererRevision.isEmpty,
                          artifact.displayListSHA256 == (try NativeEvidenceDigest.value(result.displayList)) else {
                        throw ContractError.invalid("Artifact/list identity mismatch")
                    }
                    let runs = result.displayList.operations.compactMap { operation -> GlyphRun? in
                        if case .glyphs(let run) = operation { return run }; return nil
                    }
                    guard artifact.fontUses.count == runs.count else { throw ContractError.invalid("Incomplete drawing font receipts") }
                    for (use, run) in zip(artifact.fontUses, runs) {
                        guard use.resource == result.request.resources.fonts.first(where: { $0.id == run.font }),
                              use.pointSize == run.pointSize, use.providerRevision == receipt.providerRevision else {
                            throw ContractError.invalid("Drawing used a different owner/resource/size")
                        }
                    }
                }
            case .unavailable(let d), .unsupported(let d), .rejected(let d), .failed(let d):
                try errors(d)
                guard drawing == .notRun else { throw ContractError.invalid("Drawing without laid-out input") }
            }
        case .unavailable(let d), .unsupported(let d), .failed(let d):
            try errors(d)
            guard layout == nil, drawing == .notRun else { throw ContractError.invalid("Layout/drawing after failed preparation") }
        }
        for d in cleanupDiagnostics { try validateDiagnostic(d) }
    }
    private func errors(_ diagnostics: [Diagnostic]) throws {
        guard diagnostics.contains(where: { $0.severity == .error }) else { throw ContractError.invalid("Failed stage lacks error diagnostic") }
        for d in diagnostics { try validateDiagnostic(d) }
    }
    private func validateDiagnostic(_ d: Diagnostic) throws {
        guard d.sourceProfile == request.sources.primary.profile else { throw ContractError.invalid("Diagnostic profile mismatch") }
        for span in d.spans {
            guard let source = ([request.sources.primary] + request.sources.definitions).first(where: { $0.key == span.source }) else {
                throw ContractError.invalid("Diagnostic source mismatch")
            }
            try source.validate(span)
        }
    }
    private enum CodingKeys: String, CodingKey { case token, request, compilation, preparation, layout, drawing, cleanupDiagnostics }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(token: c.decode(RequestToken.self, forKey: .token), request: c.decode(CompileRequest.self, forKey: .request),
            compilation: c.decode(CompilationAvailability.self, forKey: .compilation),
            preparation: c.decodeIfPresent(ResourcePreparationOutcome.self, forKey: .preparation),
            layout: c.decodeIfPresent(NativeOutcome.self, forKey: .layout), drawing: c.decode(NativeDrawingEvidence.self, forKey: .drawing),
            cleanupDiagnostics: c.decode([Diagnostic].self, forKey: .cleanupDiagnostics))
    }
}

package struct NativeFixtureObservation: Codable, Sendable {
    package let fixtureID: String
    package let currentToken: RequestToken
    package let currentRequest: CompileRequest
    package let reference: ReferenceResult
    package let execution: NativeExecutionEvidence
    package init(fixtureID: String, currentToken: RequestToken, currentRequest: CompileRequest,
                reference: ReferenceResult, execution: NativeExecutionEvidence) throws {
        guard currentToken == execution.token, currentRequest == execution.request else {
            throw ContractError.invalid("Stale native publication")
        }
        try execution.validate()
        self.fixtureID = fixtureID; self.currentToken = currentToken; self.currentRequest = currentRequest
        self.reference = reference; self.execution = execution
    }
    package func validate() throws {
        _ = try Self(fixtureID: fixtureID, currentToken: currentToken, currentRequest: currentRequest,
                     reference: reference, execution: execution)
    }
}

package struct NativeLabReport: Codable, Sendable {
    package let schemaVersion: Int
    package let evidenceKind: String
    package let catalogVersion: String
    package let catalogSHA256: String
    package let groupID: String
    package let implementationSHA: String
    package let operationCheckpointSHA: String
    package let host: String
    package let createdAt: String
    package let referenceComplete: Bool
    package let nativeComplete: Bool
    package let complete: Bool
    package let comparison: ComparisonState
    package let observations: [NativeFixtureObservation]

    package init(catalog: FixtureCatalog, groupID: String, implementationSHA: String,
                operationCheckpointSHA: String, observations: [NativeFixtureObservation]) throws {
        schemaVersion = 2; evidenceKind = "lab-native-stages"
        catalogVersion = catalog.catalogVersion; catalogSHA256 = try FixtureCatalogAdmission.current().catalogSHA256
        self.groupID = groupID; self.implementationSHA = implementationSHA
        self.operationCheckpointSHA = operationCheckpointSHA
        host = ProcessInfo.processInfo.operatingSystemVersionString
        createdAt = ISO8601DateFormatter().string(from: Date())
        self.observations = observations; referenceComplete = observations.allSatisfy { $0.reference.state != .pending }
        nativeComplete = true; complete = referenceComplete && nativeComplete; comparison = .notRun
        try validate(catalog: catalog)
    }
    package func validate(catalog: FixtureCatalog) throws {
        try FixtureCatalogAdmission.current().validate(catalog)
        func commit(_ value: String) -> Bool { value.count == 40 && value.allSatisfy { $0.isHexDigit && !$0.isUppercase } && value != String(repeating: "0", count: 40) }
        guard schemaVersion == 2, evidenceKind == "lab-native-stages", comparison == .notRun,
              commit(implementationSHA), commit(operationCheckpointSHA), !host.isEmpty,
              ISO8601DateFormatter().date(from: createdAt) != nil,
              catalogVersion == catalog.catalogVersion,
              catalogSHA256 == (try FixtureCatalogAdmission.current().catalogSHA256),
              let group = catalog.groups.first(where: { $0.id == groupID }),
              Set(observations.map(\.fixtureID)) == Set(group.fixtures.map(\.id)),
              observations.count == group.fixtures.count, nativeComplete,
              referenceComplete == observations.allSatisfy({ $0.reference.state != .pending }),
              complete == (referenceComplete && nativeComplete) else {
            throw ContractError.invalid("Native report envelope/row/completeness identity mismatch")
        }
        for row in observations {
            try row.validate()
            guard let fixture = group.fixtures.first(where: { $0.id == row.fixtureID }),
                  row.currentRequest.sources.primary.key.documentID == fixture.id,
                  row.currentRequest.sources.primary.profile == .katex019,
                  row.currentRequest.sources.definitions.isEmpty else {
                throw ContractError.invalid("Native report fixture/source identity mismatch")
            }
        }
    }
}
