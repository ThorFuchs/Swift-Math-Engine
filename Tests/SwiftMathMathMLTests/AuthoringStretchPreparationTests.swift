// B-owned preparation controls, not activation or a future registry substitute.
// Execute only in E's scheduled check lane. M's target-contract files are separate.
import Foundation
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum AuthoringPreparation {
    static func archive(_ text: String) -> SourceArchive {
        .init(primary: .init(key: .init(documentID: "B13.reserved.manual", revision: 1), text: text, profile: .katex019))
    }
    static func table(_ metadata: (NotationOrigin) -> TableAuthoringIntent, text: String) throws -> ValidatedNotationDocument {
        let sources = archive(text), origin = try NotationOrigin(spans: [sources.primary.span(0..<text.utf8.count)])
        let cell = NodeID(rawValue: 0), root = NodeID(rawValue: 1)
        return try .init(.init(sources: sources, registry: RegistrySnapshot.authoringPrimaryIdentity, mode: .inline,
            producer: .manualContractFixture(id: "B13.reserved.table.notSourceExecution"), root: root,
            nodes: [.init(id: cell, kind: .row([]), origin: origin),
                    .init(id: root, kind: .table(rows: [[cell]], intent: .init(environment: .array,
                        columnAlignments: [.center], authoring: metadata(origin))), origin: origin)], atomContractRevision: AuthoringContract.revision))
    }
    static func unsupported(_ doc: ValidatedNotationDocument) throws {
        let registry = try RegistrySnapshot.authoringPrimary()
        guard case .unsupported(let diagnostics) = try MathEngine(exporter: CoreExporter(registry: registry, middleSpacing: .classlessMiddle)).export(doc) else {
            Issue.record("Reserved signed/decorated intent acquired an unreviewed Core bundle"); return
        }
        #expect(diagnostics.map(\.code) == [.unsupportedFeature])
        #expect(diagnostics.allSatisfy { $0.backend == .core && !$0.spans.isEmpty })
    }
}

@Test func authoringPrimaryStaysClosedForAllSixtyFiveFrozenStretchSeeds() throws {
    struct Seeds: Decodable {
        struct Item: Decodable { let id: String, tier: String, source: String }
        let cases: [Item]
    }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let seeds = try JSONDecoder().decode(Seeds.self, from: Data(contentsOf: root.appendingPathComponent("Launch/W14/common/AUTHORING_SEEDS.json")))
    #expect(seeds.cases.count == 333)
    let stretch = seeds.cases.filter { $0.tier == "stretch" }
    #expect(stretch.count == 65 && Set(stretch.map(\.id)).count == 65)
    let registry = try RegistrySnapshot.authoringPrimary(), selection = try registry.authoringSelection()
    #expect(selection.tier == .primary && !selection.permitsNegative && !selection.permitsDashed && !selection.permitsRepeated && !selection.permitsCr)
    let compiler = TeXCompiler(registry: registry)
    for item in stretch {
        for mode in [MathMode.inline, .display] {
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: item.id, revision: 1), text: item.source, profile: .katex019)),
                registry: registry.identity, mode: mode)
            guard case .rejected(let diagnostics) = try compiler.compile(request) else {
                Issue.record("Primary activated reserved source: \(item.id)"); continue
            }
            // E/A accepted bounded arity-before-cell-command precedence for
            // these two exact primary controls (A a6325900c, E ca1f6c77).
            // Original packet/reference expectations are not runtime assertions.
            let expected: Diagnostic.Code = ["w14-285", "w14-286"].contains(item.id) ? .invalidSyntax : .unsupportedFeature
            #expect(diagnostics.map(\.code) == [expected])
            #expect(diagnostics.allSatisfy { $0.backend == .source })
        }
    }
}

@Test func authoringAllReservedNegativeSpacesRemainCoreUnsupportedAcrossStyles() throws {
    for (intent, text) in [(ExplicitSpaceIntent.negativeThinMu, #"\!"#), (.negativeMediumMu, #"\negmedspace"#), (.negativeThickMu, #"\negthickspace"#)] {
        for style in [MathStyle.display, .text, .script, .scriptScript] {
            let sources = AuthoringPreparation.archive(text), origin = try NotationOrigin(spans: [sources.primary.span(0..<text.utf8.count)])
            let space = NodeID(rawValue: 0), root = NodeID(rawValue: 1)
            let doc = try ValidatedNotationDocument(.init(sources: sources, registry: RegistrySnapshot.authoringPrimaryIdentity, mode: .inline,
                producer: .manualContractFixture(id: "B13.reserved.space.notSourceExecution"), root: root,
                nodes: [.init(id: space, kind: .row([]), origin: origin, spaceIntent: intent),
                        .init(id: root, kind: .row([space]), origin: origin, mathStyle: style)], atomContractRevision: AuthoringContract.revision))
            #expect(intent.isNegative && intent.unit == .mu)
            try AuthoringPreparation.unsupported(doc)
        }
    }
}

@Test func authoringReservedSignedDistanceAndMixedRulesRemainTypedOnlyForCore() throws {
    let negative = try AuthoringPreparation.table({ origin in .init(rowDistances: [.init(row: 0, length: .init(value: -0.25, unit: .em), origin: origin)]) }, text: #"\\[-.25em]"#)
    let dashed = try AuthoringPreparation.table({ origin in .init(horizontalRules: [.init(boundary: 0, style: .dashed, origin: origin)]) }, text: #"\hdashline"#)
    let horizontal = try AuthoringPreparation.table({ origin in .init(horizontalRules: [.init(boundary: 1, style: .solid, origin: origin), .init(boundary: 1, style: .dashed, origin: origin)]) }, text: #"\hline\hdashline"#)
    let vertical = try AuthoringPreparation.table({ origin in .init(verticalRules: [.init(boundary: 1, style: .solid, origin: origin), .init(boundary: 1, style: .dashed, origin: origin)]) }, text: "|:")
    for doc in [negative, dashed, horizontal, vertical] { try AuthoringPreparation.unsupported(doc) }
}

@Test func authoringReservedRepeatCeilingDoesNotCollapseLogicalMultiplicity() throws {
    for count in [7, 8] {
        let doc = try AuthoringPreparation.table({ origin in .init(horizontalRules: (0..<count).map { index in
            .init(boundary: 0, style: index.isMultiple(of: 2) ? .solid : .dashed, origin: origin)
        }) }, text: String(repeating: #"\hline"#, count: count))
        let root = try #require(doc.draft.nodes.first { $0.id == doc.draft.root })
        guard case .table(_, let intent) = root.kind else { throw ContractError.invalid("Missing actual typed table") }
        #expect(intent.authoring?.horizontalRules.count == count)
        try AuthoringPreparation.unsupported(doc)
    }
    #expect(throws: ContractError.limitExceeded("table rules per boundary")) {
        try AuthoringPreparation.table({ origin in .init(horizontalRules: (0..<9).map { _ in .init(boundary: 0, style: .solid, origin: origin) }) }, text: String(repeating: #"\hline"#, count: 9))
    }
}

@Test func authoringPrimaryRetainsIndependentlyAdjudicatedDiagnosticPhases() throws {
    let registry = try RegistrySnapshot.authoringPrimary(), compiler = TeXCompiler(registry: registry)
    let controls: [(String, Diagnostic.Code)] = [
        (#"\begin{array}{lc}a&b\cr c&d\end{array}"#, .invalidSyntax),
        (#"\begin{darray}{lc}a&b\cr c&d\end{darray}"#, .invalidSyntax),
        (#"\begin{array}{c}a\cr b\end{array}"#, .unsupportedFeature),
        (#"\begin{darray}{c}a\cr b\end{darray}"#, .unsupportedFeature),
        (#"\begin{matrix}a\cr b\end{matrix}"#, .unsupportedFeature),
        // The original source has no newline: its percent starts an EOF comment.
        (#"\begin{matrix}a&b\\[2%]c&d\end{matrix}"#, .unsupportedFeature),
        // Distinct real newline reaches the finite raw-payload grammar instead.
        ("\\begin{matrix}a\\\\[2%\npt]b\\end{matrix}", .invalidSyntax),
        (#"\hline a"#, .invalidSyntax),
        (#"\begin{matrix}a\hline b\end{matrix}"#, .invalidSyntax)]
    for (text, code) in controls {
        for mode in [MathMode.inline, .display] {
            let request = try CompileRequest(sources: AuthoringPreparation.archive(text), registry: registry.identity, mode: mode)
            guard case .rejected(let diagnostics) = try compiler.compile(request) else {
                Issue.record("Adjudicated negative unexpectedly compiled: \(text)"); continue
            }
            #expect(diagnostics.map(\.code) == [code])
            #expect(diagnostics.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
        }
    }
}
