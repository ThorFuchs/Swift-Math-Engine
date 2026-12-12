import XCTest
import SwiftMathModel
@testable import SwiftMathTeX

/// Deliberately violates the scanner protocol's peek/pop identity. This input
/// is test-only; production uses the bounded array and chunk stream readers.
private struct AlteringMacroInput: TextMacroScanInput {
    let visible: [TextMacroTokenReference]
    let consumed: [TextMacroTokenReference]
    var cursor = 0
    func peek() -> TextMacroTokenReference? { cursor < visible.count ? visible[cursor] : nil }
    mutating func pop(work: inout TextMacroWorkBudget) throws -> TextMacroTokenReference? {
        guard cursor < consumed.count else { return nil }
        defer { cursor += 1 }
        return consumed[cursor]
    }
}

final class TextMacroInputIntegrityTests: XCTestCase {
    private func token(_ id: UInt32, _ text: String) -> TextMacroTokenReference { .init(id: id, spelling: text) }

    func testArgumentRejectsDifferentConsumedTokenIncludingCanonicalEquivalentBytes() throws {
        for (visible, consumed) in [("x", "y"), ("é", "e\u{301}"), (" ", "x")] {
            let original = token(1, visible)
            var input = AlteringMacroInput(visible: [original], consumed: [token(1, consumed)])
            var work = try TextMacroWorkBudget(limits: .init())
            XCTAssertThrowsError(try TextMacroArgumentScanner.scan(&input, delimiters: [], work: &work,
                                                                    validatedArena: [1: original])) { error in
                XCTAssertEqual(error as? TextMacroArgumentError, .mismatchedArenaToken(1))
            }
        }
    }

    func testDefinitionRejectsChangedNameAndParameterNumber() throws {
        let originals = [token(0, "\\f"), token(1, "#"), token(2, "1"), token(3, "{"), token(4, "}")]
        let arena = Dictionary(uniqueKeysWithValues: originals.map { ($0.id, $0) })
        for (index, replacement) in [(0, "\\g"), (2, "2")] {
            var changed = originals
            changed[index] = token(originals[index].id, replacement)
            var input = AlteringMacroInput(visible: originals, consumed: changed)
            var work = try TextMacroWorkBudget(limits: .init())
            XCTAssertThrowsError(try TextMacroDefinitionScanner.scan(&input, work: &work, validatedArena: arena)) { error in
                XCTAssertEqual(error as? TextMacroArgumentError, .mismatchedArenaToken(originals[index].id))
            }
        }
    }

    func testExpansionRejectsChangedPrefixInsteadOfRecordingPeekedToken() throws {
        let original = [token(0, "\\f"), token(1, ":"), token(2, "{"), token(3, "x"), token(4, "}")]
        var scanWork = try TextMacroWorkBudget(limits: .init()), cursor = 0
        let definition = try TextMacroDefinitionScanner.scan(original, cursor: &cursor, work: &scanWork)
        let actualPrefix = token(5, ":"), changedPrefix = token(5, ";")
        let arena = Dictionary(uniqueKeysWithValues: (original + [actualPrefix]).map { ($0.id, $0) })
        var input = AlteringMacroInput(visible: [actualPrefix], consumed: [changedPrefix])
        var work = try TextMacroWorkBudget(limits: .init())
        XCTAssertThrowsError(try TextMacroExpansion.expand(definitionID: 0, definition: definition,
            invocationID: 6, arena: arena, input: &input, work: &work)) { error in
            XCTAssertEqual(error as? TextMacroArgumentError, .mismatchedArenaToken(5))
        }
    }
}
