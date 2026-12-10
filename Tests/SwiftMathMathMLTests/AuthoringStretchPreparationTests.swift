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
}





