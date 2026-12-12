import Testing
@testable import SwiftMathLayout

/// Numeric box controls, not manually constructed notation or native evidence.
struct NegatedRelationGeometryTests {
    private func box(width: Double, top: Double, bottom: Double,
                     left: Double, right: Double) -> Box {
        var box = Box(); box.width = width; box.height = top; box.depth = -bottom
        box.ink = .init(minX: left, minY: bottom, maxX: right, maxY: top)
        return box
    }

    @Test func zeroLogicalMarkWidthRetainsPhysicalInkAndRelationAdvance() throws {
        let base = box(width: 12, top: 5, bottom: 0, left: 1, right: 11)
        let mark = box(width: 0, top: 10, bottom: -3, left: -1, right: 14)
        let result = try NegatedRelationGeometry.notEqual(base: base, mark: mark)
        #expect(result.width == 12)
        #expect(result.atom == .relation && !result.isSymbol)
        #expect(result.height == 10 && result.depth == 3)
        #expect(result.ink?.minX == -1 && result.ink?.maxX == 14)
        #expect(base.width == 12 && mark.width == 0)
    }

    @Test func notElementSlashIsLeftLapWithTrailingMuNotAnAddedAdvance() throws {
        let base = box(width: 12, top: 6, bottom: -1, left: 1, right: 11)
        let slash = box(width: 8, top: 10, bottom: -3, left: 0, right: 9)
        let result = try NegatedRelationGeometry.notElementOf(membership: base, slash: slash, oneMu: 1)
        #expect(result.width == 12 && result.atom == .relation)
        #expect(result.ink?.minX == 1 && result.ink?.maxX == 12)
        #expect(result.height == 10 && result.depth == 3)
        // A narrower membership shows the leftward ink overhang; no clamp/fit.
        let narrow = box(width: 4, top: 6, bottom: -1, left: 1, right: 3)
        let overhang = try NegatedRelationGeometry.notElementOf(membership: narrow, slash: slash, oneMu: 1)
        #expect(overhang.width == 4 && overhang.ink?.minX == -5)
    }

    @Test func incorrectLogicalMarkOrInvalidMuFailsThenValidGeometryStillWorks() throws {
        let base = box(width: 12, top: 5, bottom: 0, left: 1, right: 11)
        let physicalAdvanceAsLogical = box(width: 16, top: 10, bottom: -3, left: 0, right: 14)
        #expect(throws: (any Error).self) {
            try NegatedRelationGeometry.notEqual(base: base, mark: physicalAdvanceAsLogical)
        }
        for mu in [0.0,-1.0,Double.infinity] {
            #expect(throws: (any Error).self) {
                try NegatedRelationGeometry.notElementOf(membership: base, slash: physicalAdvanceAsLogical, oneMu: mu)
            }
        }
        let zero = box(width: 0, top: 10, bottom: -3, left: 0, right: 14)
        #expect(try NegatedRelationGeometry.notEqual(base: base, mark: zero).width == 12)
    }
}
