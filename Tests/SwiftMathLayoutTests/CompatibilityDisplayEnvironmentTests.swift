import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

/// Real B source and exact E display selection, not a private table/provider.
/// Framework execution and native/PDF qualification are recorded separately.
final class CompatibilityDisplayEnvironmentTests: XCTestCase {
    private func owner(_ registry: RegistrySnapshot) throws -> KaTeXFontProvider {
        try .init(context: .featuresDisplayDotlessV2,
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
    }
    private func compiled(_ source: String, registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "D17.display-source", revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("Actual display-source compilation unavailable: " + source)
        }
        XCTAssertEqual(doc.draft.registry, registry.identity)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    private func tables(_ document: ValidatedNotationDocument) -> [(NotationNode, [[NodeID]], TableIntent)] {
        document.draft.nodes.compactMap { node in
            if case .table(let rows, let intent) = node.kind { return (node, rows, intent) }
            return nil
        }
    }
    private func laid(_ source: String, registry: RegistrySnapshot, provider: KaTeXFontProvider,
                      size: Double = 20) throws -> LayoutResult {
        let document = try compiled(source, registry: registry)
        let request = try LayoutRequest(notation: document, profile: .rhoeTeXFeaturesV5,
                                       nominalSize: DrawingPoints(size), resources: provider.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else {
            throw ContractError.invalid("Real display table layout unavailable: " + source)
        }
        XCTAssertEqual(result.request.notation, document)
        XCTAssertEqual(result.displayList.resources, provider.closure)
        return result
    }
    private func extent(_ result: LayoutResult) -> Double {
        result.displayList.metrics.ascent.value + result.displayList.metrics.descent.value
    }

    func testAllFiveDisplayFormsRetainExactAuthoredEnvironmentAndProvenance() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let cases: [(TableEnvironment, String)] = [
            (.alignStar, #"\begin{align*}a&=b\\c&=d\end{align*}"#),
            (.gatherStar, #"\begin{gather*}a\\b\end{gather*}"#),
            (.alignatStar, #"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}"#),
            (.equationStar, #"\begin{equation*}a=b\end{equation*}"#),
            (.split, #"\begin{split}a&=b\\c&=d\end{split}"#)]
        XCTAssertEqual(Set(cases.map { $0.0 }), Set(TableEnvironment.displayCases))
        for (environment, source) in cases {
            let doc = try compiled(source, registry: registry)
            let table = try XCTUnwrap(tables(doc).first)
            XCTAssertEqual(table.2.environment, environment)
            let provenance = try XCTUnwrap(table.2.displayProvenance)
            let bytes = Array(source.utf8)
            for span in [provenance.beginName, provenance.endName] {
                XCTAssertEqual(span.source, doc.draft.sources.primary.key)
                XCTAssertEqual(String(bytes: bytes[span.start..<span.end], encoding: .utf8), "{" + environment.rawValue + "}")
            }
            for size in [20.0, 40] { _ = try laid(source, registry: registry, provider: provider, size: size) }
        }
    }

    func testAlignmentPairGapsAndUnderfilledExplicitPairs() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let automatic = try laid(#"\begin{align*}a&=b&c&=d\end{align*}"#, registry: registry, provider: provider)
        let counted = try laid(#"\begin{alignat*}{2}a&=b&c&=d\end{alignat*}"#, registry: registry, provider: provider)
        XCTAssertEqual(automatic.displayList.metrics.advance.value - counted.displayList.metrics.advance.value, 20, accuracy: 1e-9)
        let underfilled = #"\begin{alignat*}{2}a&=b\end{alignat*}"#
        let doc = try compiled(underfilled, registry: registry)
        let table = try XCTUnwrap(tables(doc).first)
        XCTAssertEqual(table.2.alignmentPairs, 2)
        // Pinned array.ts measures nc from actual row length and skips c>=nc,
        // even when alignat's source argument supplied more column descriptions.
        // Retain the declared pair count without inventing absent data cells.
        XCTAssertEqual(table.2.columnAlignments, [.right, .left])
        XCTAssertEqual(table.1.first?.count, 2)
        let actual = try laid(underfilled, registry: registry, provider: provider)
        let onePair = try laid(#"\begin{alignat*}{1}a&=b\end{alignat*}"#, registry: registry, provider: provider)
        XCTAssertEqual(actual.displayList.metrics.advance, onePair.displayList.metrics.advance)
    }

    func testGatherAllowsPinnedMultipleCenteredColumnsAndHasJot() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let multi = #"\begin{gather*}a&b\\c&d\end{gather*}"#
        let doc = try compiled(multi, registry: registry)
        XCTAssertEqual(try XCTUnwrap(tables(doc).first).2.columnAlignments, [.center, .center])
        _ = try laid(multi, registry: registry, provider: provider)
        let gather = try laid(#"\begin{gather*}a\\b\end{gather*}"#, registry: registry, provider: provider)
        let array = try laid(#"\begin{darray}{c}a\\b\end{darray}"#, registry: registry, provider: provider)
        XCTAssertEqual(extent(gather) - extent(array), 6, accuracy: 1e-9, "One3TeXpt jot at nominal20")
        let equation = try laid(#"\begin{equation*}a\end{equation*}"#, registry: registry, provider: provider)
        let single = try laid(#"\begin{darray}{c}a\end{darray}"#, registry: registry, provider: provider)
        XCTAssertEqual(extent(equation), extent(single), accuracy: 1e-9)
    }

    func testSignedRowDistancesAndTrailingRowsKeepActualSourceShape() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let plain = try laid(#"\begin{gather*}a\\b\end{gather*}"#, registry: registry, provider: provider)
        let positive = try laid(#"\begin{gather*}a\\[1pt]b\end{gather*}"#, registry: registry, provider: provider)
        let negative = try laid(#"\begin{gather*}a\\[-1pt]b\end{gather*}"#, registry: registry, provider: provider)
        XCTAssertEqual(extent(positive) - extent(plain), 2, accuracy: 1e-9)
        XCTAssertEqual(extent(negative) - extent(plain), -2, accuracy: 1e-9)
        for name in ["align*", "gather*", "alignat*", "equation*", "split"] {
            let pairs = name == "alignat*" ? "{1}" : ""
            let empty = try compiled("\\begin{\(name)}\(pairs)\\end{\(name)}", registry: registry)
            XCTAssertEqual(try XCTUnwrap(tables(empty).first).1.count, 1, name)
        }
        let trailing = try compiled(#"\begin{gather*}a\\\end{gather*}"#, registry: registry)
        XCTAssertEqual(try XCTUnwrap(tables(trailing).first).1.count, 1)
    }

    func testEquationIgnoredNewlineRemainsExplicitlyUnsupported() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
        let source = SourceDocument(key: .init(documentID: "D17.equation-newline-policy", revision: 1),
            text: #"\begin{equation*}a\\b\end{equation*}"#, profile: .katex019)
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .display)
        // Pinned cr.ts can ignore this display newline under its strict policy.
        // B explicitly has not admitted that policy. Keep the real boundary
        // visible; do not disguise accepted-upstream input as invalid syntax or
        // fabricate a table/native result before a new B/E semantic admission.
        guard case .rejected(let diagnostics) = try TeXCompiler(registry: registry).compile(request) else {
            return XCTFail("Unadmitted equation ignored-newline policy changed without an explicit source contract")
        }
        XCTAssertFalse(diagnostics.isEmpty)
        XCTAssertTrue(diagnostics.contains { $0.code == .unsupportedFeature })
        XCTAssertFalse(diagnostics.contains { $0.code == .invalidSyntax })
        XCTAssertTrue(diagnostics.flatMap(\.spans).contains { $0.source == source.key && $0.end > $0.start })
    }

    func testNestedSplitAndCellStyleDoNotLeakIntoParentScope() throws {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), provider = try owner(registry)
        defer { try? provider.close() }
        let source = #"\begin{equation*}\begin{split}a&=b\\c&=d\end{split}\end{equation*}"#
        let doc = try compiled(source, registry: registry)
        XCTAssertEqual(Set(tables(doc).map { $0.2.environment }), [.equationStar, .split])
        _ = try laid(source, registry: registry, provider: provider)
        let restored = try laid(#"{\scriptstyle\begin{gather*}a\\b\end{gather*}}x"#, registry: registry, provider: provider)
        let runs = restored.displayList.operations.compactMap { operation -> GlyphRun? in
            if case .glyphs(let run) = operation { return run }
            return nil
        }
        XCTAssertEqual(runs.last?.pointSize.value, 20)
        XCTAssertTrue(runs.allSatisfy { $0.pointSize.value == 20 }, "Forced display cell style and outer scope restoration")
    }

    func testInlineAndFrozenSourceContextsDoNotAdmitTheFiveNewEnvironments() throws {
        let display = try RegistrySnapshot.featuresDisplayDotlessV2()
        let oldSelections = [try RegistrySnapshot.featuresStretchDotless(), try RegistrySnapshot.featuresPrimaryDotless()]
        for environment in TableEnvironment.displayCases {
            let argument = environment == .alignatStar ? "{1}" : ""
            let source = "\\begin{\(environment.rawValue)}\(argument)a\\end{\(environment.rawValue)}"
            for (selection, mode) in [(display, MathMode.inline)] + oldSelections.map({ ($0, MathMode.display) }) {
                let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "D17.display-gate", revision: 1),
                    text: source, profile: .katex019)), registry: selection.identity, mode: mode)
                guard case .rejected = try TeXCompiler(registry: selection).compile(request) else {
                    return XCTFail("New environment entered an inline/frozen source context")
                }
            }
        }
        XCTAssertEqual(TableEnvironment.legacyCases.count, 23)
    }
}
