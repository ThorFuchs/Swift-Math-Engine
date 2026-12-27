import Foundation
import XCTest

/// Runs the built swift-math executable as a user would.
final class SwiftMathCLITests: XCTestCase {
    private func run(_ arguments: [String], input: String = "") throws -> (status: Int32, out: Data, err: String) {
        let bundle = Bundle(for: Self.self).bundleURL
        let candidates = [bundle.appendingPathComponent("swift-math"),
                          bundle.deletingLastPathComponent().appendingPathComponent("swift-math")]
        let executable = try XCTUnwrap(candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) })
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin; process.standardOutput = stdout; process.standardError = stderr
        try process.run()
        try stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let out = stdout.fileHandleForReading.readDataToEndOfFile()
        let err = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, out, String(decoding: err, as: UTF8.self))
    }

    func testVersionAndCheck() throws {
        let version = try run(["version"])
        XCTAssertEqual(version.status, 0)
        XCTAssertTrue(String(decoding: version.out, as: UTF8.self).hasPrefix("swift-math"))
        let valid = try run(["check", "-"], input: "x+1\n")
        XCTAssertEqual(valid.status, 0); XCTAssertTrue(valid.out.isEmpty); XCTAssertEqual(valid.err, "")
        let invalid = try run(["check", "-"], input: #"\frac{a"#)
        XCTAssertEqual(invalid.status, 2); XCTAssertTrue(invalid.err.contains("error:"))
        XCTAssertEqual(try run(["render", "-"], input: "x").status, 2)
        XCTAssertEqual(try run(["render", "--format", "gif"], input: "x").status, 2)
        XCTAssertEqual(try run(["check", "--font", "katex"], input: "x").status, 2)
    }

    func testVersionFlagParseOptionsLineEndsAndStatuses() throws {
        let version = try run(["--version"])
        XCTAssertEqual(version.status, 0)
        XCTAssertTrue(String(decoding: version.out, as: UTF8.self).contains("(KaTeX 0.19.1 input)"))
        // check parses as render does, with KaTeX's options.
        XCTAssertEqual(try run(["check", "--max-expand", "5", "--trust", "--color-is-text-color"], input: "x").status, 0)
        XCTAssertEqual(try run(["check"], input: "x^2\r\n").status, 0)
        let undefined = try run(["check"], input: #"\foo"#)
        XCTAssertEqual(undefined.status, 2)
        XCTAssertTrue(undefined.err.contains("Undefined control sequence: \\foo"), undefined.err)
        XCTAssertEqual(try run(["check"], input: #"\mathbf{𝛼}"#).status, 3)
        XCTAssertEqual(try run(["check"], input: #"\def\a{\a}\a"#).status, 4)
        let missing = try run(["check", "/nonexistent/formula.tex"])
        XCTAssertEqual(missing.status, 2)
        XCTAssertTrue(missing.err.hasPrefix("swift-math: cannot read /nonexistent/formula.tex: "), missing.err)
        let unwritable = try run(["render", "--format", "svg", "-o", "/nonexistent/dir/x.svg"], input: "x")
        XCTAssertEqual(unwritable.status, 70)
        XCTAssertTrue(unwritable.err.hasPrefix("swift-math: cannot write /nonexistent/dir/x.svg: "), unwritable.err)
        // Colours: #rgb, #rrggbb and #rrggbbaa, with or without the #.
        for color in ["#abc", "abc", "1f4e79", "#1f4e7980"] {
            XCTAssertEqual(try run(["render", "--format", "svg", "--color", color], input: "x").status, 0, color)
        }
        XCTAssertEqual(try run(["render", "--format", "svg", "--color", "#ggg"], input: "x").status, 2)
        XCTAssertEqual(try run(["render", "--format", "mathml", "--error-color", "c00"], input: "x").status, 0)
    }

    func testEveryFormatOnEveryBackend() throws {
        for backend in ["katex", "stix", "plex"] {
            let svg = try run(["render", "--format", "svg", "--font", backend, "--display"], input: #"\sum_{k=1}^n \frac{1}{k^2}"#)
            XCTAssertEqual(svg.status, 0, svg.err)
            XCTAssertTrue(String(decoding: svg.out, as: UTF8.self).hasPrefix("<svg"))
            let png = try run(["render", "--format", "png", "--font", backend, "--scale", "3", "--background", "ffffff"],
                              input: #"\text{area } \pi r^2"#)
            XCTAssertEqual(png.status, 0, png.err)
            XCTAssertEqual(Array(png.out.prefix(4)), [0x89, 0x50, 0x4e, 0x47])
            let pdf = try run(["render", "--format", "pdf", "--font", backend, "--color", "#1f4e79"], input: #"\sqrt{x}"#)
            XCTAssertEqual(pdf.status, 0, pdf.err)
            XCTAssertEqual(String(decoding: pdf.out.prefix(5), as: UTF8.self), "%PDF-")
        }
    }

    func testFilesAndStylesheet() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("formula.tex"), output = root.appendingPathComponent("math.xml")
        let css = root.appendingPathComponent("math.css")
        try Data(#"\frac{1}{2}"#.utf8).write(to: input)
        let result = try run(["render", input.path, "--format", "mathml", "-o", output.path, "--stylesheet", css.path])
        XCTAssertEqual(result.status, 0, result.err)
        XCTAssertTrue(result.out.isEmpty)
        XCTAssertTrue(try String(contentsOf: output, encoding: .utf8).contains("<mfrac"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: css.path))
        XCTAssertEqual(try run(["render", input.path, "--format", "mathml", "--font", "plex"]).status, 2)
    }

    func testTypst() throws {
        let display = try run(["render", "--format", "typst", "--display"], input: #"\frac{a}{b} + \sqrt{x}"#)
        XCTAssertEqual(display.status, 0, display.err)
        XCTAssertEqual(String(decoding: display.out, as: UTF8.self), "$ frac(a, b)\\+sqrt(x) $\n")
        let approximate = try run(["render", "--format", "typst"], input: #"\smash{x}"#)
        XCTAssertEqual(approximate.status, 0, approximate.err)
        XCTAssertTrue(approximate.err.contains("fidelityLoss"), approximate.err)
        XCTAssertEqual(try run(["render", "--format", "typst", "--strict"], input: #"\smash{x}"#).status, 3)
        XCTAssertEqual(try run(["render", "--format", "typst", "--font", "plex"], input: "x").status, 2)
        XCTAssertEqual(try run(["render", "--format", "mathml", "--strict"], input: "x").status, 2)
    }

    func testOMML() throws {
        let display = try run(["render", "--format", "omml", "--display"], input: #"\frac{a}{b}"#)
        XCTAssertEqual(display.status, 0, display.err)
        XCTAssertEqual(String(decoding: display.out, as: UTF8.self),
                       #"<m:oMathPara><m:oMath><m:f><m:num><m:r><m:rPr><m:sty m:val="i"/></m:rPr><m:t>a</m:t></m:r></m:num>"#
                       + #"<m:den><m:r><m:rPr><m:sty m:val="i"/></m:rPr><m:t>b</m:t></m:r></m:den></m:f></m:oMath></m:oMathPara>"# + "\n")
        let approximate = try run(["render", "--format", "omml"], input: #"a\!b"#)
        XCTAssertEqual(approximate.status, 0, approximate.err)
        XCTAssertTrue(approximate.err.contains("fidelityLoss"), approximate.err)
        XCTAssertEqual(try run(["render", "--format", "omml", "--strict"], input: #"a\!b"#).status, 3)
        XCTAssertEqual(try run(["render", "--format", "omml", "--links"], input: "x").status, 2)
        XCTAssertEqual(try run(["render", "--format", "omml", "--font", "plex"], input: "x").status, 2)
    }

    func testODF() throws {
        let display = try run(["render", "--format", "odf", "--display"], input: #"\frac{a}{b}"#)
        XCTAssertEqual(display.status, 0, display.err)
        XCTAssertEqual(String(decoding: display.out, as: UTF8.self),
                       #"<math xmlns="http://www.w3.org/1998/Math/MathML" display="block"><semantics><mfrac><mi>a</mi><mi>b</mi></mfrac>"#
                       + #"<annotation encoding="StarMath 5.0">{{a} over {b}}</annotation>"#
                       + #"<annotation encoding="application/x-tex">\frac{a}{b}</annotation></semantics></math>"# + "\n")
        let approximate = try run(["render", "--format", "odf"], input: #"a\!b"#)
        XCTAssertEqual(approximate.status, 0, approximate.err)
        XCTAssertTrue(approximate.err.contains("fidelityLoss"), approximate.err)
        XCTAssertEqual(try run(["render", "--format", "odf", "--strict"], input: #"a\!b"#).status, 3)
        XCTAssertEqual(try run(["render", "--format", "odf", "--links"], input: "x").status, 2)
        XCTAssertEqual(try run(["render", "--format", "odf", "--font", "plex"], input: "x").status, 2)
    }

    private struct Capabilities: Decodable {
        struct Executable: Decodable { let name: String, aliases: [String], version: String }
        struct Option: Decodable { let name: String, aliases: [String], value: String?, choices: [String] }
        struct Command: Decodable { let name: String, options: [Option] }
        struct Status: Decodable { let status: Int32, meaning: String }
        let version: Int, executable: Executable, commands: [Command], exitStatuses: [Status]
    }

    func testCapabilitiesVersionAndHelpAgree() throws {
        let result = try run(["capabilities", "--json"])
        XCTAssertEqual(result.status, 0, result.err)
        let capabilities = try JSONDecoder().decode(Capabilities.self, from: result.out)
        XCTAssertEqual(capabilities.version, 1)
        XCTAssertEqual(capabilities.executable.aliases, ["mtc"])
        XCTAssertEqual(capabilities.commands.map(\.name), ["check", "render", "capabilities", "completions", "version"])
        XCTAssertEqual(capabilities.exitStatuses.map(\.status), [0, 2, 3, 4, 70])
        let version = try run(["--version", "--json"])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: version.out) as? [String: String])
        XCTAssertEqual(object, ["name": "swift-math", "version": capabilities.executable.version, "katexVersion": "0.19.1"])
        XCTAssertEqual(try run(["version", "--json"]).out, version.out)
        for command in capabilities.commands {
            let help = try run(["help", command.name])
            XCTAssertEqual(help.status, 0)
            XCTAssertEqual(try run([command.name, "--help"]).out, help.out)
            let text = String(decoding: help.out, as: UTF8.self)
            for option in command.options { XCTAssertTrue(text.contains("  " + option.name), "\(command.name) \(option.name)") }
        }
        XCTAssertEqual(try run(["help", "nothing"]).status, 2)
        XCTAssertEqual(try run([]).status, 2)
    }

    func testCompletions() throws {
        for shell in ["bash", "zsh", "fish"] {
            let result = try run(["completions", shell])
            XCTAssertEqual(result.status, 0, result.err)
            let text = String(decoding: result.out, as: UTF8.self)
            for word in ["mtc", "swift-math", "capabilities", "no-system-fonts", "katex stix plex"] {
                XCTAssertTrue(text.contains(word), "\(shell) \(word)")
            }
        }
        XCTAssertEqual(try run(["completions"]).status, 2)
        XCTAssertEqual(try run(["completions", "tcsh"]).status, 2)
    }

    func testJSONDiagnostics() throws {
        struct Line: Decodable, Equatable {
            let kind: String, version: Int, code: String, severity: String
            var span: [Int]?, status: Int32?
        }
        func lines(_ arguments: [String], input: String = "x", status: Int32) throws -> [Line] {
            let result = try run(arguments, input: input)
            XCTAssertEqual(result.status, status, result.err)
            return try result.err.split(separator: "\n").map { try JSONDecoder().decode(Line.self, from: Data($0.utf8)) }
        }
        func line(_ code: String, _ severity: String = "error", span: [Int]? = nil, status: Int32? = nil) -> Line {
            Line(kind: "diagnostic", version: 1, code: code, severity: severity, span: span, status: status)
        }
        XCTAssertEqual(try lines(["check", "--diagnostics", "json"], status: 0), [])
        XCTAssertEqual(try lines(["check", "--diagnostics", "json"], input: #"\frac{a"#, status: 2), [line("invalidSyntax", span: [5, 6])])
        XCTAssertEqual(try lines(["render", "--format", "typst", "--diagnostics=json"], input: #"\smash{x}"#, status: 0),
                       [line("fidelityLoss", "warning", span: [0, 9])])
        // A wrong call is reported in the format it asks for.
        XCTAssertEqual(try lines(["check", "--nothing", "--diagnostics", "json"], status: 2), [line("usage", status: 2)])
        XCTAssertEqual(try lines(["check", "/nonexistent/formula.tex", "--diagnostics", "json"], status: 2), [line("inputOutput", status: 2)])
        XCTAssertEqual(try lines(["check", "--diagnostics", "json"], input: String(repeating: "x", count: 65_537), status: 4),
                       [line("limit", status: 4)])
        XCTAssertEqual(try lines(["render", "--format", "svg", "-o", "/nonexistent/dir/x.svg", "--diagnostics", "json"], status: 70),
                       [line("inputOutput", status: 70)])
        XCTAssertEqual(try run(["check", "--diagnostics", "xml"], input: "x").status, 2)
    }

    func testOptionSpellings() throws {
        let plain = try run(["render", "--format", "mathml", "--macro", #"\RR=\mathbb{R}"#], input: #"\RR"#)
        XCTAssertEqual(plain.status, 0, plain.err)
        XCTAssertEqual(try run(["render", "--format=mathml", #"--macro=\RR=\mathbb{R}"#], input: #"\RR"#).out, plain.out)
        XCTAssertEqual(try run(["check", "--display=yes"], input: "x").status, 2)
        XCTAssertEqual(try run(["check", "--max-expand", "5", "--max-expand", "6"], input: "x").status, 2)
        // After -- a name may start with a hyphen.
        let dashed = try run(["check", "--", "--nothing.tex"])
        XCTAssertEqual(dashed.status, 2)
        XCTAssertTrue(dashed.err.hasPrefix("swift-math: cannot read --nothing.tex: "), dashed.err)
    }
}
