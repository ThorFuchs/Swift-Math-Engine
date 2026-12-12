import XCTest
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

/// Fixed measured-Box scalar regressions. No B/source/font/native/PDF claim.
/// A rule at the top edge counts in the height, as KaTeX's array.ts makes it.
final class TableRuleExtentRegressionTests: XCTestCase {
    private var evidence = C13AuthoringEvidence()
    private func cell(_ id: UInt32) -> Box {
        var b = Box(); b.width = 10; b.height = 4; b.depth = 2
        b.ink = .init(minX: 0, minY: -2, maxX: 10, maxY: 4)
        b.primitives = [.glyph(.main, .init(rawValue: 1), 20, 0, 0, .init(rawValue: id))]
        return b
    }
    private func measured(horizontal: [Int] = [], vertical: [Int] = []) throws -> TableLayoutGeometry {
        try .measure([[cell(11)], [cell(17)]], alignmentFractions: [0.5], beforeGaps: [0], afterGaps: [0],
            strutHeight: 16.8, strutDepth: 7.2, axis: 5,
            horizontalRuleCounts: horizontal, verticalRuleCounts: vertical, ruleThickness: 0.8,
            tableNode: .init(rawValue: 83), maximumRules: 64, maximumRulesPerBoundary: 8,
            maximumCells: 16, maximumOperations: 64)
    }
    private struct Reading: Encodable {
        let kind = "fixed-box scalar geometry, not source/native/drawing"
        let logicalWidth, logicalHeight, logicalDepth, midpoint, fenceDistance, fenceTarget: Double
        let ink: [Double]
        let cellPositions, rules: [[Double]]
    }
    private func record(_ g: TableLayoutGeometry, _ stage: String) throws {
        let d = max(g.box.height - 5, g.box.depth + 5)
        let rules = g.box.primitives.compactMap { p -> [Double]? in
            if case .rule(let x, let y, let w, let h, let owner) = p { return [x, y, w, h, Double(owner.rawValue)] }; return nil
        }
        let i = g.box.ink
        try evidence.emit(Reading(logicalWidth: g.box.width, logicalHeight: g.box.height, logicalDepth: g.box.depth,
            midpoint: (g.box.height - g.box.depth) / 2, fenceDistance: d,
            fenceTarget: max(d / 500 * 901, 2 * d - 10),
            ink: i.map { [$0.minX, $0.minY, $0.maxX, $0.maxY] } ?? [],
            cellPositions: g.placements.map { [Double($0.row), Double($0.column), $0.x, $0.y] }, rules: rules),
            test: name, stage: stage)
    }
    private func unchanged(_ a: TableLayoutGeometry, _ b: TableLayoutGeometry,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.box.width, b.box.width, file: file, line: line)
        XCTAssertEqual(a.box.height, b.box.height, file: file, line: line)
        XCTAssertEqual(a.box.depth, b.box.depth, file: file, line: line)
        XCTAssertEqual(a.rowBaselines, b.rowBaselines, file: file, line: line)
        XCTAssertEqual(a.placements.map(\.x), b.placements.map(\.x), file: file, line: line)
        XCTAssertEqual(a.placements.map(\.y), b.placements.map(\.y), file: file, line: line)
        let distanceA = max(a.box.height - 5, a.box.depth + 5), distanceB = max(b.box.height - 5, b.box.depth + 5)
        XCTAssertEqual(distanceA, distanceB, file: file, line: line)
        XCTAssertEqual(max(distanceA / 500 * 901, 2 * distanceA - 10),
                       max(distanceB / 500 * 901, 2 * distanceB - 10), file: file, line: line)
    }
    /// Width, row baselines and cell positions: what a rule never moves.
    private func samePlacement(_ a: TableLayoutGeometry, _ b: TableLayoutGeometry,
                               file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.box.width, b.box.width, file: file, line: line)
        XCTAssertEqual(a.rowBaselines, b.rowBaselines, file: file, line: line)
        XCTAssertEqual(a.placements.map(\.x), b.placements.map(\.x), file: file, line: line)
        XCTAssertEqual(a.placements.map(\.y), b.placements.map(\.y), file: file, line: line)
    }
    /// array.ts makes the hlines vlist children: a rule at the top edge adds
    /// its thickness to the height (and so to the fence input), as in KaTeX.
    func testTopRuleAddsItsThicknessToTheHeightAndKeepsCellPositions() throws {
        let control = try measured(), top = try measured(horizontal: [1, 0, 0])
        try record(control, "scalar-control"); try record(top, "scalar-top-before-assertions")
        XCTAssertEqual(control.box.height, 29); XCTAssertEqual(control.box.depth, 19)
        samePlacement(top, control)
        XCTAssertEqual(top.box.height, 29.8, accuracy: 1e-12); XCTAssertEqual(top.box.depth, 19)
        XCTAssertEqual((top.box.height - top.box.depth) / 2, 5.4, accuracy: 1e-12)
        XCTAssertEqual(max(top.box.height - 5, top.box.depth + 5), 24.8, accuracy: 1e-12)
        XCTAssertEqual(top.box.ink?.maxY ?? 0, 29.8, accuracy: 1e-12)
        XCTAssertEqual(top.box.primitives.count, control.box.primitives.count + 1)
        guard case .rule(let x, let y, let w, let h, let owner) = try XCTUnwrap(top.box.primitives.last) else {
            return XCTFail("Expected owned top rectangle")
        }
        XCTAssertEqual(x, 0); XCTAssertEqual(y, 29); XCTAssertEqual(w, 10); XCTAssertEqual(h, 0.8)
        XCTAssertEqual(owner.rawValue, 83)
    }
    func testBottomBoundaryPreservesLogicalExtentAndCarriesOriginalInk() throws {
        let control = try measured(), bottom = try measured(horizontal: [0, 0, 1])
        try record(bottom, "scalar-bottom")
        unchanged(bottom, control)
        XCTAssertEqual(bottom.box.ink?.minY ?? 0, -19)
        guard case .rule(_, let y, _, _, _) = try XCTUnwrap(bottom.box.primitives.last) else { return XCTFail("Missing bottom rectangle") }
        XCTAssertEqual(y, -19)
    }
    func testInteriorBoundaryPreservesLogicalExtentAndBothCellBaselines() throws {
        let control = try measured(), interior = try measured(horizontal: [0, 1, 0])
        try record(interior, "scalar-interior")
        unchanged(interior, control)
        guard case .rule(_, let y, _, _, _) = try XCTUnwrap(interior.box.primitives.last) else { return XCTFail("Missing interior rectangle") }
        XCTAssertEqual(y, 5)
    }
    func testCrossingBoundariesExpandInkAndTheTopRuleAddsItsThickness() throws {
        let control = try measured(), crossing = try measured(horizontal: [1, 0, 1], vertical: [1, 1])
        try record(crossing, "scalar-crossings-before-assertions")
        samePlacement(crossing, control)
        XCTAssertEqual(crossing.box.height, 29.8, accuracy: 1e-12); XCTAssertEqual(crossing.box.depth, 19)
        XCTAssertEqual(crossing.box.ink?.minX ?? 0, -0.4, accuracy: 1e-12)
        XCTAssertEqual(crossing.box.ink?.maxX ?? 0, 10.4, accuracy: 1e-12)
        XCTAssertEqual(crossing.box.ink?.minY ?? 0, -19)
        XCTAssertEqual(crossing.box.ink?.maxY ?? 0, 29.8, accuracy: 1e-12)
        XCTAssertEqual(crossing.box.primitives.count, control.box.primitives.count + 4)
    }
    func testZeroSpanRemainsExplicitlyUnavailableAndEmptyControlHasNoRule() throws {
        XCTAssertThrowsError(try TableLayoutGeometry.measure([[Box()]], alignmentFractions: [0.5], beforeGaps: [0], afterGaps: [0],
            strutHeight: 16.8, strutDepth: 7.2, axis: 5, horizontalRuleCounts: [1, 0], ruleThickness: 0.8,
            tableNode: .init(rawValue: 83), maximumRules: 8, maximumRulesPerBoundary: 8, maximumCells: 16, maximumOperations: 64)) { error in
                guard let e = error as? TableLayoutGeometry.Unavailable, case .zeroRuleExtent = e else { return XCTFail("Wrong zero-span disposition") }
            }
        let empty = try TableLayoutGeometry.measure([], alignmentFractions: [], beforeGaps: [], afterGaps: [],
            strutHeight: 16.8, strutDepth: 7.2, axis: 5, maximumCells: 16, maximumOperations: 64)
        XCTAssertEqual(empty.box.width, 0); XCTAssertEqual(empty.box.height, 0); XCTAssertEqual(empty.box.depth, 0)
        XCTAssertTrue(empty.box.primitives.isEmpty)
    }
}
