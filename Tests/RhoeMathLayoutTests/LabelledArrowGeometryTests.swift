import XCTest
import RhoeMathModel
@testable import RhoeMathLayout

final class LabelledArrowGeometryTests: XCTestCase {
    func testPinnedRecipesPreserveComponentsMinimumsAndUnscaledEndPieces() throws {
        let recipes: [(StretchArrowCommand, [String], Double, Double)] = [
            (.left,["leftarrow"],1.469,0.522), (.right,["rightarrow"],1.469,0.522),
            (.doubleLeft,["doubleleftarrow"],1.526,0.560), (.doubleRight,["doublerightarrow"],1.526,0.560),
            (.both,["leftarrow","rightarrow"],1.75,0.522), (.doubleBoth,["doubleleftarrow","doublerightarrow"],1.75,0.560),
            (.hookLeft,["leftarrow","righthook"],1.08,0.522), (.hookRight,["lefthook","rightarrow"],1.08,0.522),
            (.twoHeadLeft,["twoheadleftarrow"],0.888,0.334), (.twoHeadRight,["twoheadrightarrow"],0.888,0.334),
            (.harpoonLeftUp,["leftharpoon"],0.888,0.522), (.harpoonRightUp,["rightharpoon"],0.888,0.522),
            (.harpoonLeftDown,["leftharpoondown"],0.888,0.522), (.harpoonRightDown,["rightharpoondown"],0.888,0.522),
            (.harpoonsLeftRight,["leftharpoonplus","rightharpoondownplus"],1.75,0.716),
            (.harpoonsRightLeft,["leftharpoondownplus","rightharpoonplus"],1.75,0.716),
            (.toFrom,["leftToFrom","rightToFrom"],1.75,0.528), (.mapsto,["leftmapsto","rightarrow"],1.5,0.522),
            (.longEqual,["longequal"],0.888,0.334), (.rightLeftArrows,["baraboveleftarrow","rightarrowabovebar"],1.75,0.901),
            (.rightEquilibrium,["baraboveshortleftharpoon","rightharpoonaboveshortbar"],1.75,0.716),
            (.leftEquilibrium,["shortbaraboveleftharpoon","shortrightharpoonabovebar"],1.75,0.716)]
        XCTAssertEqual(Set(recipes.map(\.0)).count, StretchArrowCommand.allCases.count)
        for (command, names, minimum, height) in recipes {
            let short = try LabelledArrowGeometry.plan(command, width: 0, axis: 5, em: 20)
            let long = try LabelledArrowGeometry.plan(command, width: 100, axis: 5, em: 20)
            XCTAssertEqual(short.width, minimum * 20, accuracy: 1e-10, command.rawValue)
            XCTAssertEqual(LabelledArrowGeometry.height(command, em: 20), height * 20, accuracy: 1e-10, command.rawValue)
            XCTAssertEqual(short.paths.map(\.name), names, command.rawValue)
            XCTAssertEqual(long.paths.map(\.name), names, command.rawValue)
            for path in short.paths + long.paths {
                XCTAssertEqual(path.scaleX, 0.02, accuracy: 1e-12, command.rawValue)
                XCTAssertEqual(path.scaleY, 0.02, accuracy: 1e-12, command.rawValue)
                XCTAssertGreaterThan(path.elementCount, 0, command.rawValue)
                XCTAssertFalse(try path.elements().isEmpty, command.rawValue)
            }
            XCTAssertGreaterThan(long.width, short.width, command.rawValue)
        }
        XCTAssertThrowsError(try LabelledArrowGeometry.plan(.right, width: 8001, axis: 5, em: 20))
    }
}
