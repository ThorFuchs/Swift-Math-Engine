import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
@testable import SwiftMathTeX

/// The port of KaTeX's mhchem extension against the extension itself.
final class MhchemTests: XCTestCase {
    /// Every argument of the fixture (Tools/Chemistry/make_fixture.cjs) becomes
    /// the same TeX as in KaTeX, and is rejected where KaTeX rejects it.
    func testTranslationMatchesKaTeX() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let path = ProcessInfo.processInfo.environment["MHCHEM_FIXTURE"]
        let url = path.map(URL.init(fileURLWithPath:)) ?? root.appendingPathComponent("Fixtures/TeX/MHCHEM_REFERENCE.json")
        let cases = try JSONDecoder().decode([[String?]].self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(cases.count, 1_000)
        var failures: [String] = []
        for entry in cases {
            guard entry.count == 3, let name = entry[0], let argument = entry[1],
                  let command = Mhchem.Command(rawValue: "\\" + name) else { return XCTFail("Malformed fixture") }
            let tex = try? Mhchem.tex(argument, command: command, limit: 65_536)
            if tex.map({ Array($0.utf8) }) != entry[2].map({ Array($0.utf8) }) {
                failures.append("\\\(name){\(argument)}\n  KaTeX: \(entry[2] ?? "rejected")\n  Swift: \(tex ?? "rejected")")
            }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) differ:\n" + failures.prefix(12).joined(separator: "\n"))
    }

    private static let registry = Result { try RegistrySnapshot.everydaySource() }
    private func compile(_ text: String, macros: [String: String] = [:]) throws -> CompileOutcome {
        let registry = try Self.registry.get()
        let source = SourceDocument(key: .init(documentID: "mhchem", revision: 1), text: text, profile: SourceContract.sourceProfile)
        return try TeXCompiler(registry: registry).compile(
            CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline, macros: macros))
    }

    /// The notation without the places in the source.
    private func notation(_ text: String, macros: [String: String] = [:], file: StaticString = #filePath, line: UInt = #line) throws -> [String] {
        switch try compile(text, macros: macros) {
        case .compiled(let document): return document.draft.nodes.map { "\($0.kind) \(String(describing: $0.fontScope))" }
        case .rejected(let diagnostics):
            XCTFail("\(text): \(diagnostics.first?.message ?? "rejected")", file: file, line: line)
        case .notRun: XCTFail("\(text): not compiled", file: file, line: line)
        }
        return []
    }

    private func diagnostic(_ text: String, file: StaticString = #filePath, line: UInt = #line) throws -> Diagnostic? {
        guard case .rejected(let diagnostics) = try compile(text) else { XCTFail("Must reject: \(text)", file: file, line: line); return nil }
        return diagnostics.first
    }

    func testFormulaIsTheNotationOfItsTeX() throws {
        for (command, argument) in [(Mhchem.Command.ce, "2 H2O"), (.ce, "SO4^2- + Ba^2+ -> BaSO4 v"), (.ce, "A <=>[x][y] B"),
                                    (.ce, "^{227}_{90}Th+"), (.ce, "A\\bond{~-}B"), (.pu, "123 kJ//mol"), (.pu, "1.2e3 m s^-1"), (.pu, "5 µm"), (.ce, "A ?")] {
            let tex = try Mhchem.tex(argument, command: command, limit: 65_536)
            XCTAssertEqual(try notation(command.rawValue + "{" + argument + "}"), try notation(tex), argument)
        }
    }

    /// mhchem.js puts these into \mathrm, which draws them as they are.
    func testUprightTextTakesPunctuationAndUnicode() throws {
        for symbol in ["?", "!", "[", "]", #"\{"#, #"\}"#, "µ"] {
            XCTAssertFalse(try notation(#"\mathrm{a"# + symbol + "}").isEmpty)
        }
    }

    func testChemistryInMacros() throws {
        let water = try notation(#"\ce{H2O}"#)
        XCTAssertEqual(try notation(#"\newcommand{\w}{\ce{H2O}}\w"#), water)
        XCTAssertEqual(try notation(#"\newcommand{\w}[1]{\ce{#1}}\w{H2O}"#), water)
        XCTAssertEqual(try notation(#"\def\w#1{\ce{H#1O}}\w2"#), water)
        XCTAssertEqual(try notation(#"\edef\w{\ce{H2O}}\w"#), water)
        XCTAssertEqual(try notation(#"\edef\w{\noexpand\ce{H2O}}\w"#), water)
        XCTAssertEqual(try notation(#"\w"#, macros: [#"\w"#: #"\ce{H2O}"#]), water)
        XCTAssertEqual(try notation(#"\w{H2O}"#, macros: [#"\w"#: #"\ce{#1}"#]), water)
        // Formulas that define \ce themselves, as was needed before the engine knew it.
        XCTAssertEqual(try notation(#"\newcommand{\ce}[1]{\mathrm{#1}}\ce{x}"#), try notation(#"\mathrm{x}"#))
        XCTAssertEqual(try notation(#"\renewcommand{\ce}[1]{\mathrm{#1}}\ce{x}"#), try notation(#"\mathrm{x}"#))
        XCTAssertEqual(try notation(#"\ce{x}"#, macros: [#"\ce"#: #"\mathrm{#1}"#]), try notation(#"\mathrm{x}"#))
    }

    /// mhchem reads spaces that TeX skips after a control word.
    func testSpacesAfterControlWordsReachMhchem() throws {
        let spaced = try notation(try Mhchem.tex(#"\Delta H"#, command: .ce, limit: 65_536))
        XCTAssertEqual(try notation(#"\ce{\Delta H}"#), spaced)
        XCTAssertEqual(try notation(#"\newcommand{\x}{\ce{\Delta H}}\x"#), spaced)
        XCTAssertEqual(try notation(#"\x"#, macros: [#"\x"#: #"\ce{\Delta H}"#]), spaced)
        XCTAssertEqual(try notation(#"\pu{\mu }"#), try notation(#"{\mathrm{\mu}}"#))
        // KaTeX 0.19.1 reads "Na +" here, an addition: its positions belong to two different texts.
        XCTAssertEqual(try notation(#"\newcommand{\x}[1]{\ce{Na#1}}\x{+}"#), try notation(#"\ce{Na+}"#))
    }

    func testFailuresNameTheCommandAndItsPlace() throws {
        let bond = try XCTUnwrap(try diagnostic(#"x+\ce{A\bond{x}B}"#))
        XCTAssertEqual(bond.code, .invalidSyntax)
        XCTAssertEqual(bond.message, #"\ce: Unknown bond type (x)"#)
        XCTAssertEqual(bond.spans.first?.start, 2)
        XCTAssertEqual(bond.spans.first?.end, 5)
        XCTAssertEqual(try diagnostic(#"\ce{H2"#)?.message, #"Missing or unterminated argument for \ce"#)
        XCTAssertEqual(try diagnostic(#"\pu"#)?.message, #"Missing or unterminated argument for \pu"#)
    }

    /// Input that grows with every level or macro ends at a limit, not in memory or time.
    func testWorkIsBounded() throws {
        func nested(_ open: String, _ close: String, _ depth: Int) -> String {
            String(repeating: open, count: depth) + "A" + String(repeating: close, count: depth)
        }
        for text in [nested(#"\ce{A"#, "}", 60), #"\ce{"# + nested(#"^{\ce{"#, "}}", 22) + "}",
                     #"\def\a{\ce{\a}}\a"#, #"\ce{"# + String(repeating: "H2O + ", count: 5_000) + "}",
                     #"\pu{"# + String(repeating: "m", count: 60_000) + "}"] {
            XCTAssertEqual(try diagnostic(text)?.code, .resourceExhausted, String(text.prefix(40)))
        }
    }

    /// The deepest nesting that is accepted fits a thread with a small stack.
    func testDeepestNestingFitsASmallStack() {
        let depth = Mhchem.nestingLimit + 1
        let argument = String(repeating: #"\ce{A"#, count: depth) + String(repeating: "}", count: depth)
        let done = expectation(description: "parsed")
        let worker = Thread {
            _ = try? Mhchem.tex(argument, command: .ce, limit: 65_536)
            done.fulfill()
        }
        worker.stackSize = 512 * 1024
        worker.start()
        wait(for: [done], timeout: 60)
    }
}
