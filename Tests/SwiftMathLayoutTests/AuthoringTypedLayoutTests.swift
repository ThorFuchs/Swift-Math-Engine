import XCTest
import Darwin
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

/// Direct shared-schema controls, explicitly separate from actual B-source tests.
final class AuthoringTypedLayoutTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func space(_ value: ExplicitSpaceIntent, style: MathStyle = .text,
                       mode: MathMode = .inline) throws -> ValidatedNotationDocument {
        let command: String
        switch value {
        case .thinMu: command = #"\thinspace"#
        case .mediumMu: command = #"\medspace"#
        case .thickMu: command = #"\thickspace"#
        case .halfEm: command = #"\enspace"#
        case .em: command = #"\quad"#
        case .doubleEm: command = #"\qquad"#
        case .negativeThinMu: command = #"\!"#
        case .negativeMediumMu: command = #"\negmedspace"#
        case .negativeThickMu: command = #"\negthickspace"#
        }
        let token: String
        switch style { case .display: token = #"\displaystyle "#; case .text: token = #"\textstyle "#
        case .script: token = #"\scriptstyle "#; case .scriptScript: token = #"\scriptscriptstyle "# }
        let prefix = "{" + token, text = prefix + command + "}"
        let source = SourceDocument(key: .init(documentID: "C13.typed-space." + value.rawValue + "." + String(describing: style), revision: 1), text: text, profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(prefix.utf8.count..<(prefix.utf8.count + command.utf8.count))])
        let leaf = NotationNode(id: .init(rawValue: 91), kind: .row([]), origin: origin, spaceIntent: value)
        let root = NotationNode(id: .init(rawValue: 37), kind: .row([leaf.id]),
            origin: .init(spans: [try source.span(0..<text.utf8.count)]), mathStyle: style)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringPrimaryIdentity,
            mode: mode, producer: .manualContractFixture(id: "C13.shared-typed-only"), root: root.id,
            nodes: [root, leaf], atomContractRevision: AuthoringContract.revision))
    }
    private func table(_ authoring: TableAuthoringIntent?, empty: Bool = false) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C13.typed-table", revision: 1), text: "C13 direct typed metadata fixture; not a TeX compilation", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
        let cell = NotationNode(id: .init(rawValue: 91), kind: .row([]), origin: origin)
        let root = NotationNode(id: .init(rawValue: 37), kind: .table(rows: empty ? [] : [[cell.id]],
            intent: .init(environment: .array, columnAlignments: empty ? [] : [.center], authoring: authoring)), origin: origin)
        return try .init(.init(sources: .init(primary: source), registry: RegistrySnapshot.authoringPrimaryIdentity,
            mode: .inline, producer: .manualContractFixture(id: "C13.shared-typed-only"), root: root.id,
            nodes: empty ? [root] : [root, cell], atomContractRevision: AuthoringContract.revision))
    }
    private func origin() throws -> NotationOrigin {
        let s = SourceDocument(key: .init(documentID: "C13.typed-table", revision: 1), text: "C13 direct typed metadata fixture; not a TeX compilation", profile: .katex019)
        return .init(spans: [try s.span(0..<s.text.utf8.count)])
    }
    private func outcome(_ doc: ValidatedNotationDocument, _ provider: KaTeXFontProvider,
                         size: Double = 20) throws -> NativeOutcome {
        let request = try LayoutRequest(notation: doc, profile: provider.context.layoutProfile,
                                       nominalSize: DrawingPoints(size), resources: provider.closure)
        try evidence.emit(request, test: name, stage: "typed-layout-request-not-B")
        let value = try KaTeXLayout(metrics: provider.metrics).layout(request)
        try evidence.emit(C13AuthoringEvidence.Layout(request: request, outcome: value), test: name, stage: "typed-layout-not-B-not-drawn")
        return value
    }
    func testSharedStructuralValidationRejectsOffGridNonfiniteAndConflictingMetadata() throws {
        let o = try origin()
        XCTAssertThrowsError(try table(.init(rowDistances: [.init(row: 1, length: .init(value: 1, unit: .em), origin: o)])))
        XCTAssertThrowsError(try table(.init(rowDistances: [.init(row: 0, length: .init(value: .nan, unit: .pt), origin: o)])))
        XCTAssertThrowsError(try table(.init(horizontalRules: [.init(boundary: 2, style: .solid, origin: o)])))
        XCTAssertThrowsError(try table(.init(verticalRules: [.init(boundary: 2, style: .solid, origin: o)])))
        XCTAssertThrowsError(try table(.init(horizontalRules: Array(repeating: .init(boundary: 0, style: .solid, origin: o), count: 9))))
    }
}
