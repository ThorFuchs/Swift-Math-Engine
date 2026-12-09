import Darwin
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
@testable import SwiftMathLayout

/// Actual B source + real same-thread C provider/preparation/layout. No Core
/// call, Quartz/PDF, reference, optical or timing result is claimed by these tests.
final class EmptyFractionSourceTests: XCTestCase {
    private let styles: [(String, Double, Double, Double, Double, Double)] = [
        ("\\displaystyle ", 1, 0.677, 0.686, 0.24, 0.48),
        ("\\textstyle ", 1, 0.394, 0.345, 0.168, 0.408),
        ("\\scriptstyle ", 0.7, 0.384, 0.344, 0.12, 0.288),
        ("\\scriptscriptstyle ", 0.5, 0.387, 0.532, 0.12, 0.24)
    ]

    private func withOwner<T: Sendable>(_ body: (RegistrySnapshot, KaTeXFontProvider) throws -> T) throws -> T {
        let registry = try RegistrySnapshot.featuresConvergenceDotless()
        return try withOwner(registry: registry, context: .featuresEmptyFractions) { owner in
            try body(registry, owner)
        }
    }
    private func withOwner<T: Sendable>(registry: RegistrySnapshot, context: KaTeXPreparationContext,
                                       _ body: (KaTeXFontProvider) throws -> T) throws -> T {
        let thread = pthread_self()
        let owner = try KaTeXFontProvider(context: context, selection: registry.fontStyleSelection(),
            operatorSelection: registry.operatorDelimiterSelection(), tableSelection: registry.tableSelection(),
            authoringSelection: registry.authoringSelection(), featureSelection: registry.featureSelection())
        do {
            let value = try body(owner)
            XCTAssertNotEqual(pthread_equal(thread, pthread_self()), 0)
            try owner.close()
            return value
        } catch {
            try owner.close()
            throw error
        }
    }
    private func compile(_ text: String, registry: RegistrySnapshot, mode: MathMode,
                         key: String) throws -> ValidatedNotationDocument {
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: key, revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode)
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("C19 required actual source did not compile")
        }
        XCTAssertEqual(document.draft.sources, request.sources)
        XCTAssertEqual(document.draft.registry, request.registry)
        return document
    }
    private func lay(_ document: ValidatedNotationDocument, owner: KaTeXFontProvider,
                     size: Double) throws -> LayoutResult {
        let request = try LayoutRequest(notation: document, profile: owner.context.layoutProfile,
            nominalSize: DrawingPoints(size), resources: owner.closure)
        guard case .prepared(let receipt) = try owner.prepare(.init(profile: request.profile, resources: request.resources)) else {
            throw ContractError.invalid("C19 actual resource preparation unavailable")
        }
        XCTAssertEqual(receipt.providerRevision, owner.producerRevision)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(request) else {
            throw ContractError.invalid("C19 required actual layout unavailable")
        }
        XCTAssertEqual(result.request, request)
        XCTAssertEqual(result.displayList.resources, owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes), Set(document.draft.nodes.map(\.id)))
        return result
    }
    private func rules(_ result: LayoutResult) -> [(MathRect, NodeID?)] {
        result.displayList.operations.compactMap { if case .fillRule(let rect, let node) = $0 { return (rect, node) }; return nil }
    }
    private func outerFraction(_ doc: ValidatedNotationDocument) throws -> NotationNode {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var id = doc.draft.root
        for _ in 0..<128 {
            let n = try XCTUnwrap(nodes[id])
            switch n.kind {
            case .fraction: return n
            case .group(let child): id = child
            case .row(let ids) where ids.count == 1: id = ids[0]
            default: throw ContractError.invalid("No wrapper-owned outer fraction")
            }
        }
        throw ContractError.invalid("C19 wrapper bound")
    }
    private func copy(_ result: LayoutResult, profile: LayoutProfile? = nil,
                      producer: DisplayProducer? = nil, metrics: FormulaMetrics? = nil,
                      operations: [DisplayOperation]? = nil) throws -> LayoutResult {
        let request = try LayoutRequest(notation: result.request.notation, profile: profile ?? result.request.profile,
            nominalSize: result.request.nominalSize, resources: result.request.resources, overflow: result.request.overflow)
        let old = result.displayList
        let list = try DisplayList(profile: request.profile, resources: old.resources, metrics: metrics ?? old.metrics,
            producer: producer ?? old.producer, operations: operations ?? old.operations,
            budgets: old.budgets, knownNodes: Set(old.knownNodes))
        return try LayoutResult(request: request, displayList: list)
    }

    func testActualCanonicalAndFirstLevelWrappersAllStylesModesSizesHaveAuthenticBlankGeometry() throws {
        try withOwner { registry, owner in
            for (s, style) in styles.enumerated() {
                for mode in [MathMode.inline, .display] {
                    for size in [20.0, 40] {
                        for (i, source) in ["\\frac{}{}", "{\\frac{}{}}", "\\frac{}{}\\frac{}{}"].enumerated() {
                            let doc = try compile(style.0 + source, registry: registry, mode: mode, key: "C19.blank.\(s).\(mode).\(size).\(i)")
                            let result = try lay(doc, owner: owner, size: size), m = result.displayList.metrics
                            XCTAssertTrue(result.displayList.operations.isEmpty)
                            XCTAssertEqual(m.advance.value, 0.24 * size * style.1 * (i == 2 ? 2 : 1), accuracy: 1e-9)
                            XCTAssertEqual(m.ascent.value, style.2 * size * style.1, accuracy: 1e-9)
                            XCTAssertEqual(m.descent.value, style.3 * size * style.1, accuracy: 1e-9)
                            XCTAssertEqual(m.mathAxis.value, 0.25 * size * style.1, accuracy: 1e-9)
                            XCTAssertEqual(m.inkBounds.width.value, 0)
                            XCTAssertEqual(m.inkBounds.height.value, 0)
                            XCTAssertTrue(try KaTeXEmptyFractionValidation.permits(result, expectedResources: owner.closure))
                        }
                    }
                }
            }
        }
    }

    func testActualNestedEmptyChildrenKeepPaddingAndRequireOriginalOuterRule() throws {
        try withOwner { registry, owner in
            for (s, style) in styles.enumerated() {
                for mode in [MathMode.inline, .display] {
                    for size in [20.0, 40] {
                        let doc = try compile(style.0 + "\\frac{\\frac{}{}}{\\frac{}{}}", registry: registry,
                            mode: mode, key: "C19.nested.\(s).\(mode).\(size)")
                        let result = try lay(doc, owner: owner, size: size)
                        let bar = try XCTUnwrap(rules(result).only)
                        let node = try outerFraction(doc)
                        XCTAssertEqual(bar.1, node.id)
                        XCTAssertEqual(node.origin.spans.first?.source, doc.draft.sources.primary.key)
                        XCTAssertEqual(bar.0.width.value, style.4 * size, accuracy: 1e-9)
                        XCTAssertEqual(result.displayList.metrics.advance.value, style.5 * size, accuracy: 1e-9)
                        XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(result, expectedResources: owner.closure))
                        let dropped = try copy(result, operations: []) // synthetic missing-bar negative
                        XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(dropped, expectedResources: owner.closure))
                    }
                }
            }
        }
    }

    func testActualOneEmptyPositiveAndScriptChildrenNeverAcquireBlankEligibility() throws {
        try withOwner { registry, owner in
            for (s, style) in styles.enumerated() {
                for mode in [MathMode.inline, .display] {
                    for size in [20.0, 40] {
                        for (i, source) in ["\\frac{}{x}", "\\frac{x}{}", "\\frac{x}{y}", "\\frac{}{}_i^2"].enumerated() {
                            let doc = try compile(style.0 + source, registry: registry, mode: mode, key: "C19.paint.\(s).\(mode).\(size).\(i)")
                            let result = try lay(doc, owner: owner, size: size)
                            XCTAssertEqual(rules(result).count, i == 3 ? 0 : 1)
                            XCTAssertTrue(result.displayList.operations.contains { if case .glyphs = $0 { return true }; return false })
                            XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(result, expectedResources: owner.closure))
                            XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(copy(result, operations: []), expectedResources: owner.closure))
                        }
                    }
                }
            }
        }
    }

    func testActualThreeZeroInkNullSpaceControlsPaintPositiveBarsAndRejectDroppedCopies() throws {
        try withOwner { registry, owner in
            let controls = ["\\frac{\\left.\\right.}{}", "\\frac{}{\\left.\\right.}",
                            "\\frac{\\left.\\right.}{\\left.\\right.}"]
            for (s, style) in styles.enumerated() {
                for mode in [MathMode.inline, .display] {
                    for size in [20.0, 40] {
                        for (i, source) in controls.enumerated() {
                            let doc = try compile(style.0 + source, registry: registry, mode: mode, key: "C19.null.\(s).\(mode).\(size).\(i)")
                            let result = try lay(doc, owner: owner, size: size)
                            let bar = try XCTUnwrap(rules(result).only)
                            XCTAssertEqual(bar.1, try outerFraction(doc).id)
                            XCTAssertGreaterThan(bar.0.width.value, 0)
                            XCTAssertGreaterThan(bar.0.height.value, 0)
                            XCTAssertFalse(result.displayList.operations.contains { if case .glyphs = $0 { return true }; return false })
                            XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(result, expectedResources: owner.closure))
                            XCTAssertFalse(try KaTeXEmptyFractionValidation.permits(copy(result, operations: []), expectedResources: owner.closure))
                        }
                    }
                }
            }
        }
    }

    func testBlankResultCopiesRejectProfileProducerMetricsResourcesAndZeroAreaInjection() throws {
        try withOwner { registry, owner in
            let doc = try compile("\\frac{}{}", registry: registry, mode: .display, key: "C19.mutation")
            let result = try lay(doc, owner: owner, size: 20)
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(copy(result, profile: .rhoeTeXFeaturesV6), expectedResources: owner.closure))
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(copy(result, producer: .manualContractFixture(id: "C19.changed")), expectedResources: owner.closure))
            let m = result.displayList.metrics
            let changed = try FormulaMetrics(advance: DrawingPoints(m.advance.value + 1), ascent: m.ascent,
                descent: m.descent, mathAxis: m.mathAxis, inkBounds: m.inkBounds)
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(copy(result, metrics: changed), expectedResources: owner.closure))
            let declared = try FontClosure(resolution: owner.closure.resolution, fonts: owner.closure.fonts, stage: .declared)
            XCTAssertThrowsError(try KaTeXEmptyFractionValidation.permits(result, expectedResources: declared))
            let zeroRule = try MathRect(origin: .init(x: .zero, y: .zero), width: .zero, height: DrawingPoints(1))
            XCTAssertThrowsError(try copy(result, operations: [.fillRule(zeroRule, node: try outerFraction(doc).id)]))
            let badList = try DisplayList(profile: result.request.profile, resources: owner.closure, metrics: m,
                producer: result.displayList.producer, operations: [], knownNodes: [])
            XCTAssertThrowsError(try LayoutResult(request: result.request, displayList: badList))
        }
    }

    func testSourceOwnedNewLaneGeometryGuardsClassifyInvalidAndUnrepresentableValues() throws {
        let registry = try RegistrySnapshot.featuresConvergenceDotless()
        let node = try outerFraction(compile("\\frac{}{}", registry: registry, mode: .display, key: "C19.guards"))
        let style = Style.explicit(.display)
        func code(_ n: Box, nominal: Double) -> Diagnostic.Code? {
            do {
                _ = try EmptyFractionGeometry.plan(numerator: n, denominator: Box(), style: style, nominal: nominal, bar: true, node: node)
                XCTFail("Expected synthetic guard refusal")
            } catch let failure as EmptyFractionGeometry.Failure {
                XCTAssertEqual(failure.spans, node.origin.spans)
                XCTAssertTrue(failure.message.contains(String(node.id.rawValue)))
                return failure.code
            } catch { XCTFail("Unexpected guard error: \(error)") }
            return nil
        }
        var bad = Box(); bad.width = -1
        XCTAssertEqual(code(bad, nominal: 20), .invalidNotation)
        bad.width = .infinity
        XCTAssertEqual(code(bad, nominal: 20), .invalidNotation)
        XCTAssertEqual(code(Box(), nominal: .leastNonzeroMagnitude), .resourceExhausted)
        bad.width = .leastNonzeroMagnitude
        XCTAssertEqual(code(bad, nominal: 20), .resourceExhausted)
    }

    func testHistoricalEmptyFailureStaysAndPositiveNewLaneGeometryConservesOldConvergence() throws {
        let oldRegistries = [(try RegistrySnapshot.featuresDisplayDotlessV2(), KaTeXPreparationContext.featuresDisplayDotlessV2),
                             (try RegistrySnapshot.featuresConvergenceDotless(), .featuresConvergenceDotless)]
        for (registry, context) in oldRegistries {
            try withOwner(registry: registry, context: context) { owner in
                let doc = try compile("\\frac{}{}", registry: registry, mode: .display, key: "C19.old.\(context)")
                let request = try LayoutRequest(notation: doc, profile: context.layoutProfile, nominalSize: DrawingPoints(20), resources: owner.closure)
                guard case .prepared = try owner.prepare(.init(profile: request.profile, resources: request.resources)) else {
                    throw ContractError.invalid("C19 historical preparation unavailable")
                }
                XCTAssertThrowsError(try KaTeXLayout(metrics: owner.metrics).layout(request)) { error in
                    XCTAssertEqual(error as? ContractError, .invalid("Empty rule"))
                }
            }
        }
        try withOwner { registry, newOwner in
            try withOwner(registry: registry, context: .featuresConvergenceDotless) { oldOwner in
                for (i, source) in ["\\frac{x}{y}", "\\frac{}{x}", "\\frac{x}{}", "\\dfrac{x}{y}"].enumerated() {
                    let doc = try compile(source, registry: registry, mode: .display, key: "C19.conserve.\(i)")
                    let old = try lay(doc, owner: oldOwner, size: 20).displayList
                    let new = try lay(doc, owner: newOwner, size: 20).displayList
                    // v2 changes only new-F outbound ink representation. Keep
                    // every logical metric/paint value exact; old ink is frozen.
                    XCTAssertEqual(old.metrics.advance, new.metrics.advance)
                    XCTAssertEqual(old.metrics.ascent, new.metrics.ascent)
                    XCTAssertEqual(old.metrics.descent, new.metrics.descent)
                    XCTAssertEqual(old.metrics.mathAxis, new.metrics.mathAxis)
                    let before = old.metrics.inkBounds, after = new.metrics.inkBounds
                    XCTAssertLessThanOrEqual(after.origin.x.value, before.origin.x.value)
                    XCTAssertLessThanOrEqual(after.origin.y.value, before.origin.y.value)
                    XCTAssertGreaterThanOrEqual(after.origin.x.value + after.width.value, before.origin.x.value + before.width.value)
                    XCTAssertGreaterThanOrEqual(after.origin.y.value + after.height.value, before.origin.y.value + before.height.value)
                    XCTAssertEqual(old.operations, new.operations)
                    XCTAssertEqual(old.resources, new.resources)
                    XCTAssertEqual(old.knownNodes, new.knownNodes)
                    XCTAssertNotEqual(old.producer, new.producer)
                }
            }
        }
    }

    func testActualNewFPublicInkContainsFinalOwnedRulesAcrossStylesModesAndSizes() throws {
        try withOwner { registry, owner in
            for (s, style) in styles.enumerated() {
                for mode in [MathMode.inline, .display] {
                    for size in [20.0, 40] {
                        let sources = ["\\frac{}{a}", "\\frac{\\frac{}{}}{a}",
                            "\\frac{\\left.\\right.}{}", "\\frac{}{\\left.\\right.}",
                            "\\frac{\\left.\\right.}{\\left.\\right.}", "{\\frac{a}{b}}_i^A"]
                        for (i, source) in sources.enumerated() {
                            let doc = try compile(style.0 + source, registry: registry, mode: mode,
                                key: "C20.bounds.\(s).\(mode).\(size).\(i)")
                            let result = try lay(doc, owner: owner, size: size)
                            XCTAssertEqual(result.displayList.producer,
                                .layoutEngine(revision: "W20.C.katex-layout.empty-fractions.v2"))
                            let bounds = result.displayList.metrics.inkBounds
                            let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
                            XCTAssertFalse(rules(result).isEmpty)
                            for (rule, id) in rules(result) {
                                let node = try XCTUnwrap(nodes[try XCTUnwrap(id)])
                                guard case .fraction = node.kind else { return XCTFail("Rule lost fraction owner") }
                                XCTAssertEqual(node.origin.spans.first?.source, doc.draft.sources.primary.key)
                                XCTAssertGreaterThan(rule.width.value, 0); XCTAssertGreaterThan(rule.height.value, 0)
                                XCTAssertLessThanOrEqual(bounds.origin.x.value, rule.origin.x.value)
                                XCTAssertLessThanOrEqual(bounds.origin.y.value, rule.origin.y.value)
                                XCTAssertGreaterThanOrEqual(bounds.origin.x.value + bounds.width.value, rule.origin.x.value + rule.width.value)
                                XCTAssertGreaterThanOrEqual(bounds.origin.y.value + bounds.height.value, rule.origin.y.value + rule.height.value)
                            }
                        }
                    }
                }
            }
        }
    }
}

private extension Array {
    var only: Element? { count == 1 ? first : nil }
}
