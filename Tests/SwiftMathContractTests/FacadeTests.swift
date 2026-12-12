import Testing
import Foundation
import SwiftMathEngine
import SwiftMathModel
import SwiftMathContractFixtures

@Test func absentDependenciesNeverSucceed() throws {
    let notation = try ContractFixtures.notation(fixtureID: "g00-f03")
    let request = try CompileRequest(sources: notation.draft.sources, registry: notation.draft.registry, mode: notation.draft.mode)
    let resources = try ContractFixtures.drawingResources()
    let engine = MathEngine()
    guard case .unavailable(let diagnostics) = try engine.compile(request) else { Issue.record("Absent compiler succeeded"); return }
    #expect(diagnostics.first?.component == .source)
    guard case .unavailable = try engine.prepare(.init(profile: .katex019, resources: resources)),
          case .unavailable = try engine.layout(.init(notation: notation, profile: .katex019, nominalSize: DrawingPoints(20), resources: resources)),
          case .unavailable = try engine.export(notation) else { Issue.record("Absent backend succeeded"); return }
}

@Test func facadeRejectsManualSourceCompilationAndWrongPreparationIdentity() throws {
    let notation = try ContractFixtures.notation(fixtureID: "g00-f03")
    struct ManualCompiler: CompatibilityCompiling {
        let value: ValidatedNotationDocument
        func compile(_ request: CompileRequest) -> CompileOutcome { .compiled(value) }
    }
    let request = try CompileRequest(sources: notation.draft.sources, registry: notation.draft.registry, mode: notation.draft.mode)
    #expect(throws: ContractError.self) { try MathEngine(compiler: ManualCompiler(value: notation)).compile(request) }
    struct WrongPreparer: MathResourcePreparing {
        func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
            .prepared(try .init(request: .init(profile: .openTypeSharedText, resources: request.resources), providerRevision: "test-only-mismatch"))
        }
    }
    #expect(throws: ContractError.self) {
        try MathEngine(preparer: WrongPreparer()).prepare(.init(profile: .katex019, resources: ContractFixtures.drawingResources()))
    }
}

@Test func independentRadicalDrawingFixtureKeepsUnitsOriginsAndStandInIdentity() throws {
    let list = try ContractFixtures.radicalBaselineDisplayList()
    #expect(list.metrics.inkBounds.origin.x.value < 0)
    #expect(list.metrics.advance.value == 32)
    #expect(list.knownNodes.count == 12)
    #expect(list.producer == .manualContractFixture(id: "W01.radical-baseline.v1"))
    #expect(try JSONDecoder().decode(DisplayList.self, from: InspectionEncoding.encode(list)) == list)
}
