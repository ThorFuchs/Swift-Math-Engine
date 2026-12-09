import Foundation
import Testing
import SwiftMathModel
import SwiftMathCatalog

private func tableDocument(rows: [[NodeID]], intent: TableIntent,
                           revision: String = TableContract.revision,
                           extras: [NotationNode] = [], budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
    let source = SourceDocument(key: .init(documentID: "E13.manual.table", revision: 1), text: "", profile: .katex019)
    let origin = NotationOrigin(spans: [try source.span(0..<0)])
    let table = NotationNode(id: .init(rawValue: 0), kind: .table(rows: rows, intent: intent), origin: origin)
    let ids = Set(rows.flatMap { $0 })
    let cells = ids.filter { id in !extras.contains { $0.id == id } }.map {
        NotationNode(id: $0, kind: .row([]), origin: .init(spans: origin.spans, recipeID: TableContract.paddingRecipeID))
    }
    return try .init(.init(sources: .init(primary: source), registry: try RegistrySnapshot.tablesPrimaryIdentity,
        mode: .inline, producer: .manualContractFixture(id: "E13 structural contract only; source/native notRun"),
        root: table.id, nodes: [table] + cells + extras, atomContractRevision: revision), budgets: budgets)
}

@Test func tablesRequireExplicitSchemaAndRoundTripWithoutChangingOldSelection() throws {
    let old = try RegistrySnapshot.operatorsAndDelimiters(), new = try RegistrySnapshot.tablesPrimary()
    #expect(old.manifest.schemaVersion == 5 && new.manifest.schemaVersion == 6)
    #expect(old.identity.digest.hex == "53d37d78be3be138bc3710e928828a7fb3be89a3e6ccb6a270ecf73d8d194e2f")
    #expect(old.manifest.symbols == new.manifest.symbols && old.manifest.fontStyle == new.manifest.fontStyle)
    #expect(old.manifest.operatorDelimiter == new.manifest.operatorDelimiter)
    #expect(new.manifest.table?.environments == TableEnvironment.primary)
    #expect(new.tableEnvironment(named: "pmatrix") == .pmatrix && new.tableEnvironment(named: "matrix*") == nil)
    #expect(throws: (any Error).self) { try old.tableSelection() }
    #expect(try new.tableSelection().registry == new.identity)
    #expect(try new.operatorDelimiterSelection().registry == new.identity)
    let doc = try tableDocument(rows: [[.init(rawValue: 1), .init(rawValue: 2)]],
        intent: .init(environment: .matrix, columnAlignments: [.center, .center]))
    #expect(doc.schemaVersion == 6)
    #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
    #expect(throws: (any Error).self) {
        try tableDocument(rows: [], intent: .init(environment: .matrix, columnAlignments: []), revision: OperatorDelimiterContract.revision)
    }
}

@Test func tableValidationRejectsSharedPaddingRaggednessAndDimensionExhaustion() throws {
    let a = NodeID(rawValue: 1), b = NodeID(rawValue: 2)
    #expect(throws: (any Error).self) {
        try tableDocument(rows: [[a, a]], intent: .init(environment: .matrix, columnAlignments: [.center, .center]))
    }
    #expect(throws: (any Error).self) {
        try tableDocument(rows: [[a], [b, .init(rawValue: 3)]], intent: .init(environment: .array, columnAlignments: [.left, .right]))
    }
    #expect(throws: ContractError.limitExceeded("table dimensions")) {
        try TableContract.validate(rows: Array(repeating: [], count: 1_025), intent: .init(environment: .matrix, columnAlignments: []), budgets: .init())
    }
    let row = Array(repeating: a, count: 256)
    #expect(throws: ContractError.limitExceeded("table cells")) {
        try TableContract.validate(rows: Array(repeating: row, count: 65), intent: .init(environment: .matrix, columnAlignments: Array(repeating: .center, count: 256)), budgets: .init())
    }
    try TableContract.validate(rows: Array(repeating: row, count: 64), intent: .init(environment: .matrix, columnAlignments: Array(repeating: .center, count: 256)), budgets: .init())
    #expect(throws: ContractError.limitExceeded("table cells")) {
        try TableContract.validate(rows: [[a,b]], intent: .init(environment: .matrix, columnAlignments: [.center,.center]), budgets: .init(nodes: 1))
    }
}

@Test func tableIntentKeepsBoundedEnvironmentSemanticsAndEmptyPolicy() throws {
    _ = try tableDocument(rows: [], intent: .init(environment: .cases, columnAlignments: []))
    _ = try tableDocument(rows: [[.init(rawValue: 1)]], intent: .init(environment: .cases, columnAlignments: [.left]))
    #expect(throws: (any Error).self) {
        try tableDocument(rows: [[.init(rawValue: 1)]], intent: .init(environment: .cases, columnAlignments: [.right]))
    }
    #expect(throws: (any Error).self) {
        try TableContract.validate(rows: [], intent: .init(environment: .alignedat, columnAlignments: [], alignmentPairs: Int.max), budgets: .init())
    }
    #expect(throws: (any Error).self) {
        try TableContract.validate(rows: [], intent: .init(environment: .matrix, columnAlignments: [], alignmentPairs: 1), budgets: .init())
    }
    #expect(TableEnvironment.smallmatrix.cellStyle == .script)
    #expect(TableEnvironment.dcases.cellStyle == .display && TableEnvironment.cases.cellStyle == .text)
}

@Test func tableBoundaryResetsInheritedFontAndRejectsForgedPaddingProvenance() throws {
    let source = SourceDocument(key: .init(documentID: "E13.table-scope", revision: 1), text: "x", profile: .katex019)
    let origin = NotationOrigin(spans: [try source.span(0..<1)])
    let root = NotationNode(id: .init(rawValue: 0), kind: .group(.init(rawValue: 1)), origin: origin, fontScope: .roman)
    let table = NotationNode(id: .init(rawValue: 1), kind: .table(rows: [[.init(rawValue: 2)]], intent: .init(environment: .matrix, columnAlignments: [.center])), origin: origin)
    let atom = NotationNode(id: .init(rawValue: 2), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: origin)
    let draft = NotationDraft(sources: .init(primary: source), registry: try RegistrySnapshot.tablesPrimaryIdentity,
        mode: .inline, producer: .manualContractFixture(id: "scope validation only"), root: root.id,
        nodes: [root,table,atom], atomContractRevision: TableContract.revision)
    _ = try ValidatedNotationDocument(draft)
    let forged = NotationNode(id: atom.id, kind: .row([]), origin: .init(spans: origin.spans, recipeID: TableContract.paddingRecipeID))
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
            producer: draft.producer, root: root.id, nodes: [root,table,forged], atomContractRevision: TableContract.revision))
    }
}

@Test func tableCellCannotCaptureAnOuterFenceMiddleOwner() throws {
    let source = SourceDocument(key: .init(documentID: "E13.table-fence-boundary", revision: 1), text: "", profile: .katex019)
    let origin = NotationOrigin(spans: [try source.span(0..<0)])
    let root = NodeID(rawValue: 0), left = NodeID(rawValue: 1), body = NodeID(rawValue: 2)
    let right = NodeID(rawValue: 3), middle = NodeID(rawValue: 4)
    func marker(_ id: NodeID, _ spelling: String, _ side: DelimiterSide, _ cls: AtomClass) throws -> NotationNode {
        let d = try #require(OperatorDelimiterContract.delimiterDefinition(id: spelling))
        return .init(id: id, kind: .atom(text: d.logicalText, role: .symbol, atomClass: cls, variant: .normal), origin: origin,
            delimiterIntent: .init(definitionID: d.id, side: side, atomClass: cls,
                size: .automatic(fence: root, participatesInSizing: side != .middle)))
    }
    let nodes = [NotationNode(id: root, kind: .row([left,body,right]), origin: origin,
            fenceIntent: .init(left: left, body: body, right: right)),
        try marker(left, "(", .left, .open),
        NotationNode(id: body, kind: .table(rows: [[middle]], intent: .init(environment: .matrix, columnAlignments: [.center])), origin: origin),
        try marker(right, ")", .right, .close), try marker(middle, "|", .middle, .relation)]
    #expect(throws: (any Error).self) {
        try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: try RegistrySnapshot.tablesPrimaryIdentity,
            mode: .inline, producer: .manualContractFixture(id: "Invalid outer-owner capture; no source/native execution"),
            root: root, nodes: nodes, atomContractRevision: TableContract.revision))
    }
}
