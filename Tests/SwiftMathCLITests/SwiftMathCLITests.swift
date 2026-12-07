import Foundation
import XCTest

#if os(macOS) || os(Linux)
final class SwiftMathCLITests: XCTestCase {
    private func runCLI(_ arguments: [String], input: String = "") throws -> (Int32, String, String) {
        let bundle = Bundle(for: Self.self).bundleURL
        let candidates = [bundle.appendingPathComponent("swift-math"),
                          bundle.deletingLastPathComponent().appendingPathComponent("swift-math")]
        let executable = try XCTUnwrap(candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }))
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
        return (process.terminationStatus, String(decoding: out, as: UTF8.self), String(decoding: err, as: UTF8.self))
    }

    func testVersionAndStdinChecks() throws {
        let version = try runCLI(["version"])
        XCTAssertEqual(version.0, 0); XCTAssertTrue(version.1.contains("swift-math")); XCTAssertEqual(version.2, "")
        let valid = try runCLI(["check", "-"], input: "x+1")
        XCTAssertEqual(valid.0, 0); XCTAssertEqual(valid.1, ""); XCTAssertEqual(valid.2, "")
        let invalid = try runCLI(["check", "-"], input: "x^")
        XCTAssertEqual(invalid.0, 2); XCTAssertEqual(invalid.1, ""); XCTAssertTrue(invalid.2.contains("invalidSyntax"))
    }

    func testFileInputAndOutputStreams() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("formula.tex"), output = root.appendingPathComponent("math.xml"), css = root.appendingPathComponent("math.css")
        try Data(#"\frac{1}{2}"#.utf8).write(to: input)
        let result = try runCLI(["render", input.path, "--format", "mathml", "-o", output.path, "--stylesheet", css.path])
        XCTAssertEqual(result.0, 0); XCTAssertEqual(result.1, ""); XCTAssertTrue(result.2.contains("fidelityLoss"))
        XCTAssertTrue(try String(contentsOf: output, encoding: .utf8).contains("<mfrac"))
        XCTAssertFalse(try Data(contentsOf: css).isEmpty)
        let standard = try runCLI(["render", "-", "--format", "mathml"], input: "x")
        XCTAssertEqual(standard.0, 0); XCTAssertTrue(standard.1.contains("<math")); XCTAssertTrue(standard.2.contains("stylesheet"))
    }

    #if os(macOS) || os(Linux)
    func testSVGFromStdinAndFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("input.tex"), output = root.appendingPathComponent("output.svg")
        try Data(#"\frac{x}{2}"#.utf8).write(to: input)
        let written = try runCLI(["render", input.path, "--format", "svg", "-o", output.path])
        XCTAssertEqual(written.0, 0); XCTAssertEqual(written.1, ""); XCTAssertEqual(written.2, "")
        XCTAssertTrue(try String(contentsOf: output, encoding: .utf8).contains("<svg"))
        let standard = try runCLI(["render", "-", "--format", "svg"], input: "x")
        XCTAssertEqual(standard.0, 0); XCTAssertTrue(standard.1.contains("<path")); XCTAssertEqual(standard.2, "")
        let katex = try runCLI(["render", "-", "--format", "svg", "--profile", "katex"], input: "x")
        XCTAssertEqual(katex.0, 0); XCTAssertTrue(katex.1.contains("<path")); XCTAssertEqual(katex.2, "")
        let badProfile = try runCLI(["render", "--format", "svg", "--profile", "unknown"])
        XCTAssertEqual(badProfile.0, 2); XCTAssertTrue(badProfile.2.contains("profile"))
        let malformed = try runCLI(["render", "-", "--format", "svg"], input: "x^")
        XCTAssertEqual(malformed.0, 2); XCTAssertEqual(malformed.1, ""); XCTAssertTrue(malformed.2.contains("invalidSyntax"))
        let wrongOption = try runCLI(["render", "--format", "svg", "--stylesheet", output.path])
        XCTAssertEqual(wrongOption.0, 2)
    }
    #endif

    func testStableFailureCodes() throws {
        let unsupported = try runCLI(["render", "--format", "unknown"])
        XCTAssertEqual(unsupported.0, 3); XCTAssertEqual(unsupported.1, ""); XCTAssertTrue(unsupported.2.contains("unavailable"))
        let missing = try runCLI(["check", "/nonexistent/swift-math-input"])
        XCTAssertEqual(missing.0, 5); XCTAssertEqual(missing.1, ""); XCTAssertFalse(missing.2.isEmpty)
        let usage = try runCLI(["unknown"])
        XCTAssertEqual(usage.0, 2); XCTAssertEqual(usage.1, ""); XCTAssertFalse(usage.2.isEmpty)
        let oversized = try runCLI(["check", "-"], input: String(repeating: "x", count: 65_537))
        XCTAssertEqual(oversized.0, 4); XCTAssertEqual(oversized.1, ""); XCTAssertTrue(oversized.2.contains("limit"))
    }
}
#endif
