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
}
