import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX

/// Macro expansion is a pre-stage of the one grammar (ADR 0001): every case
/// compiles through the ordinary compiler and is judged by the notation it yields.
final class MacroExpansionTests: XCTestCase {
    private static let registry = Result { try RegistrySnapshot.w24EverydaySource() }
    private func compile(_ text: String, budgets: EngineBudgets = .init(), revision: UInt64 = 1) throws -> CompileOutcome {
        let registry = try Self.registry.get()
        let source = SourceDocument(key: .init(documentID: "macro-expansion", revision: revision), text: text, profile: W24Contract.sourceProfile)
        let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline, budgets: budgets)
        return try TeXCompiler(registry: registry).compile(request)
    }

    private func atoms(_ text: String) throws -> [String]? {
        guard case .compiled(let document) = try compile(text) else { return nil }
        return document.draft.nodes.compactMap { node -> String? in
            if case .atom(let value, _, _, _) = node.kind { return value }; return nil
        }
    }

    private func assertRejectsAndRecovers(_ text: String, file: StaticString = #filePath, line: UInt = #line) throws {
        guard case .rejected(let diagnostics) = try compile(text) else { return XCTFail("Must reject: \(text)", file: file, line: line) }
        XCTAssertTrue(diagnostics.contains { $0.severity == .error }, text, file: file, line: line)
        guard case .compiled = try compile("x+1") else { return XCTFail("Fresh request did not recover after \(text)", file: file, line: line) }
    }

    func testExpansionYieldsTheExpectedAtoms() throws {
        let cases: [(String, [String])] = [
            (#"\def\f{x}\f"#, ["x"]),
            (#"\def\f{x+x}\f"#, ["x", "+", "x"]),
            (#"\newcommand{\f}[1]{#1^2}\f{x}"#, ["x", "2"]),
            (#"\newcommand{\f}{x}{\renewcommand{\f}{y}\f}\f"#, ["y", "x"]),
            (#"\newcommand{\f}{x}\providecommand{\f}{y}\f"#, ["x"]),
            (#"\def\a{x}\edef\f{\a}\def\a{y}\f"#, ["x"]),
            (#"{\xdef\f{x}}\f"#, ["x"]),
            (#"\newcommand{\f}[1]{\frac{#1}{2}}\f{x}"#, ["x", "2"]),
            (#"\TextOrMath{q}{\frac{x}{y}}"#, ["x", "y"]),
            (#"\@firstoftwo{x}{y}"#, ["x"]),
            (#"\@secondoftwo{x}{y}"#, ["y"]),
            (#"\def\a{\b}\def\b{x}\expandafter\def\a{y}\b"#, ["y"]),
            (#"\def\a{\b}\def\b{x}\expandafter\expandafter\expandafter\def\a{y}\b"#, ["y"]),
            (#"\edef\f{\TextOrMath{x}{\frac{x}{y}}}\f"#, ["x", "y"]),
            (#"\def\a{\b}\def\b{x}\edef\f{\expandafter\a\b}\f"#, ["x", "x"]),
            (#"\expandafter x\TextOrMath{a}{b}"#, ["x", "b"]),
            (#"\expandafter x\frac{1}{2}"#, ["x", "1", "2"]),
            (#"\renewcommand{\TextOrMath}[2]{#1}\TextOrMath{x}{y}"#, ["x"]),
            (#"\edef\f{\frac{x}{y}}\f"#, ["x", "y"]),
            (#"\edef\f{\alpha}\f"#, ["α"]),
            (#"\def\a{x}\edef\f{\noexpand\a}\def\a{y}\f"#, ["y"]),
            (#"\edef\f#1#{#1}\f1^{23}"#, ["1", "2", "3"]),
            (#"\newcommand{\f}[10]{#1}\f1234567890"#, ["1"])
        ]
        for (source, expected) in cases { XCTAssertEqual(try atoms(source), expected, source) }
    }

    func testStructuresFromMacrosMatchTheDirectSource() throws {
        for (wrapped, direct) in [(#"\def\f{y^2}\f"#, "y^2"), (#"\def\f{\frac{x}{y}}\f"#, #"\frac{x}{y}"#),
                                  (#"\def\f{\sqrt[3]{x}}\f"#, #"\sqrt[3]{x}"#), (#"\def\f#1{\frac{#1}{\sqrt{#1}}}\f x"#, #"\frac{x}{\sqrt{x}}"#)] {
            guard case .compiled(let a) = try compile(wrapped), case .compiled(let b) = try compile(direct) else {
                return XCTFail("Both must compile: \(wrapped)")
            }
            XCTAssertEqual(a.draft.nodes.map(\.kind), b.draft.nodes.map(\.kind), wrapped)
        }
    }

    func testTeXPrimitivesMatchTheDirectSource() throws {
        let cases: [(String, String)] = [
            (#"\global\let\f=a\f"#, "a"), (#"\let\foo\alpha\foo"#, #"\alpha"#), (#"\let\f= a\f"#, "a"),
            (#"{\global\let\f=a}\f"#, "{}a"), (#"\global\long\def\f{a}\f"#, "a"), (#"\long\def\f{a}\f"#, "a"),
            (#"\def\a{b}\let\c\a\def\a{d}\c\a"#, "bd"), (#"\let\bgroup={\bgroup a}"#, "{a}"),
            (#"\futurelet\foo\bar x"#, #"\bar x"#), (#"\global\futurelet\f a b\f"#, "ab"), (#"\futurelet\f ab\f"#, "abb"),
            (#"\@ifnextchar{x}{y}{z}x"#, "yx"), (#"\@ifnextchar{x}{y}{z} w"#, "zw"),
            (#"\char"41"#, #"\mathrm{A}"#), (#"\char'101"#, #"\mathrm{A}"#), (#"\char65"#, #"\mathrm{A}"#),
            (#"\char`a"#, #"\mathrm{a}"#), (#"\@char{66}"#, #"\mathrm{B}"#), (#"\char"2B"#, "+"),
            (#"\message{x}y"#, "y"), (#"\errmessage x y"#, "y"), (#"\show\x y"#, "y"), (#"\noexpand\alpha"#, #"\alpha"#),
            (#"\def\f{a}\noexpand\f b"#, "b"), (#"\providecommand{x}{y}x"#, "x"), (#"\renewcommand{x}{y}x"#, "y"),
            (#"\expandafter"#, ""), (#"\expandafter x"#, "x"), (#"\let x"#, ""), (#"\futurelet x"#, ""), (#"\noexpand"#, "")]
        for (wrapped, direct) in cases {
            guard case .compiled(let a) = try compile(wrapped), case .compiled(let b) = try compile(direct) else {
                return XCTFail("Both must compile: \(wrapped)")
            }
            XCTAssertEqual(a.draft.nodes.map(\.kind), b.draft.nodes.map(\.kind), wrapped)
        }
        for source in [#"\global x"#, #"\global\newcommand{\f}{x}"#, #"\let"#, #"\let{=a"#, #"\char"G"#, #"\char"#,
                       #"\@char{x}"#, #"\newcommand{x}{y}"#, #"{\let\f=a}\f"#] {
            try assertRejectsAndRecovers(source)
        }
    }

    func testMalformedSourcesRejectAndTheCompilerRecovers() throws {
        for source in [#"\TextOrMath{x}"#, #"\expandafter x\undefined"#, #"\expandafter x\noexpand\a"#,
                       #"\edef\f{\iff}\f"#, #"\edef\f{\noexpand\unknown}\f"#, #"\edef\f{\expandafter}\f"#,
                       #"\newcommand{\f}[999999999999999999999999999]{x}"#, #"\newcommand{\frac}{x}"#,
                       #"\renewcommand{\notreal}{x}"#, #"\newcommand{\f}{x}\newcommand{\f}{y}"#, #"\edef\f{\notreal}"#,
                       "\\frac1", "\\sqrt[3{x}", "\\sqrt[3]", "x^", "x^1^2"] {
            try assertRejectsAndRecovers(source)
        }
        for source in ["\\frac12", "\\sqrt x", "\\sqrt[{1+2}]{x}", "x^{a+b}_2"] {
            guard case .compiled = try compile(source) else { return XCTFail("Valid input failed: \(source)") }
        }
    }

    func testExpansionBudgetsAreChargedAndRecovered() throws {
        for (source, steps) in [(#"\def\f{\f}\f"#, 8), (#"\def\f{\expandafter a\f}\f"#, 12)] {
            guard case .rejected(let diagnostics) = try compile(source, budgets: .init(expansionSteps: steps)) else {
                return XCTFail("Recursive expansion must exhaust its budget: \(source)")
            }
            XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted }, source)
            guard case .compiled = try compile("x") else { return XCTFail("Fresh request failed after budget rejection") }
        }
        guard case .rejected(let diagnostics) = try compile("\\edef\\f{" + String(repeating: "x", count: 1001) + "}\\f") else {
            return XCTFail("Expanded output must be charged")
        }
        XCTAssertTrue(diagnostics.contains { $0.code == .resourceExhausted })
    }

    /// Every pinned audit case either compiles or rejects with an error, and the
    /// same compiler serves the next request.
    func testPinnedAuditCasesAllEndCleanly() throws {
        struct Inputs: Decodable { struct Item: Decodable { let id, source: String }; let cases: [Item] }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for file in ["MACRO_AUDIT_CASES.json", "MACRO_CASES.json"] {
            let input = try JSONDecoder().decode(Inputs.self, from: Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/TeX/" + file)))
            XCTAssertFalse(input.cases.isEmpty)
            for (index, item) in input.cases.enumerated() {
                if case .rejected(let errors) = try compile(item.source, revision: UInt64(index + 1)) {
                    XCTAssertTrue(errors.contains { $0.severity == .error }, item.id)
                    guard case .compiled = try compile("x+1", revision: UInt64(10_000 + index)) else { return XCTFail("Recovery failed after " + item.id) }
                }
            }
        }
    }
}
