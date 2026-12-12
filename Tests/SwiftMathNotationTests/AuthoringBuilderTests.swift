import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation

private func authoringBuilderRequest(_ budgets: EngineBudgets = .init()) throws -> CompileRequest {
    try .init(sources: .init(primary: .init(key: .init(documentID: "B13.builder", revision: 1), text: #"\quad"#, profile: .katex019)),
        registry: RegistrySnapshot.authoringPrimaryIdentity, mode: .inline, budgets: budgets)
}

@Test func authoringBuilderPreservesActualEmptySpaceIntentAndRoundTrip() throws {
    let request = try authoringBuilderRequest(), origin = try NotationOrigin(spans: [request.sources.primary.span(0..<5)], recipeID: AuthoringContract.spaceRecipeID)
    var builder = NotationBuilder(request: request)
    let root = try builder.append(.row([]), origin: origin, spaceIntent: .em)
    let doc = try builder.finalize(root: root, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision)
    #expect(doc.schemaVersion == 7 && doc.draft.nodes[0].spaceIntent == .em && doc.draft.nodes[0].glueIntent == nil)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
}

@Test func authoringBuilderRejectsConflictsMissingAuthoredCoverageAndSharedChildren() throws {
    let request = try authoringBuilderRequest(), origin = try NotationOrigin(spans: [request.sources.primary.span(0..<5)])
    var conflict = NotationBuilder(request: request)
    let root = try conflict.append(.row([]), origin: origin, glueIntent: .thin, spaceIntent: .em)
    #expect(throws: ContractError.self) { try conflict.finalize(root: root, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision) }
    var synthetic = NotationBuilder(request: request)
    let empty = try synthetic.append(.row([]), origin: .init(spans: [request.sources.primary.span(0..<0)]), spaceIntent: .em)
    #expect(throws: ContractError.self) { try synthetic.finalize(root: empty, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision) }
    var shared = NotationBuilder(request: request)
    let space = try shared.append(.row([]), origin: origin, spaceIntent: .em)
    let row = try shared.append(.row([space, space]), origin: origin)
    #expect(throws: ContractError.self) { try shared.finalize(root: row, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision) }
    // A new registry alone must not admit authoring metadata under old schema6.
    var old = NotationBuilder(request: request)
    let wrong = try old.append(.row([]), origin: origin, spaceIntent: .em)
    #expect(throws: ContractError.self) { try old.finalize(root: wrong, compilerRevision: "B13.builder", atomContractRevision: TableContract.revision) }
}

@Test func authoringBuilderDirectSubstackRecipeCountsOnlyGeneratedTableRootsGlobally() throws {
    let request = try authoringBuilderRequest(.init(expansionSteps: 1)), origin = try NotationOrigin(spans: [request.sources.primary.span(0..<5)])
    let generated = NotationOrigin(spans: origin.spans, recipeID: AuthoringContract.substackRecipeID)
    var builder = NotationBuilder(request: request)
    let cell = try builder.append(.row([]), origin: origin)
    let inner = try builder.append(.table(rows: [[cell]], intent: .init(environment: .subarray, columnAlignments: [.center])), origin: generated)
    _ = try builder.finalize(root: inner, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision)
    let outer = try builder.append(.table(rows: [[inner]], intent: .init(environment: .subarray, columnAlignments: [.center])), origin: generated)
    #expect(throws: ContractError.limitExceeded("built-in expansions")) {
        try builder.finalize(root: outer, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision)
    }
    var invalid = NotationBuilder(request: request)
    let fake = try invalid.append(.row([]), origin: generated)
    #expect(throws: ContractError.self) { try invalid.finalize(root: fake, compilerRevision: "B13.builder", atomContractRevision: AuthoringContract.revision) }
}
