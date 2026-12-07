import Foundation
import SwiftMathEngine
#if os(Linux)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else { fail("usage: swift-math check|render|version [file|-]", code: 2) }
if command == "version" {
    guard args.count == 1 else { fail("version takes no arguments", code: 2) }
    print("swift-math development (SM07.1)")
    exit(0)
}
guard command == "check" || command == "render" else { fail("unknown command: \(command)", code: 2) }
var input: String?, output: String?, format: String?, stylesheet: String?, profile: String?
var index = 1
while index < args.count {
    let arg = args[index]
    if arg == "--format" || arg == "-o" || arg == "--output" || arg == "--stylesheet" || arg == "--profile" {
        index += 1
        guard index < args.count else { fail("missing value for \(arg)", code: 2) }
        if arg == "--format" { guard format == nil else { fail("duplicate format", code: 2) }; format = args[index] }
        else if arg == "--stylesheet" { guard stylesheet == nil, args[index] != "-" else { fail("invalid stylesheet destination", code: 2) }; stylesheet = args[index] }
        else if arg == "--profile" { guard profile == nil else { fail("duplicate profile", code: 2) }; profile = args[index] }
        else { guard output == nil else { fail("duplicate output", code: 2) }; output = args[index] }
    } else if arg.hasPrefix("-") && arg != "-" { fail("unknown option: \(arg)", code: 2) }
    else { guard input == nil else { fail("multiple input files", code: 2) }; input = arg }
    index += 1
}
if command == "render" {
    guard let format else { fail("render requires --format mathml, svg, png or pdf", code: 2) }
    guard ["mathml", "svg", "png", "pdf"].contains(format) else { fail("output format is unavailable: \(format)", code: 3) }
    if format != "mathml" && stylesheet != nil { fail("--stylesheet is only available for MathML", code: 2) }
    if format == "mathml" && profile != nil { fail("--profile is only available for physical output", code: 2) }
    if let profile, profile != "katex" && profile != "opentype" { fail("unknown layout profile: \(profile)", code: 2) }
}
if command == "check" && (format != nil || output != nil || stylesheet != nil || profile != nil) { fail("check does not accept an output or format", code: 2) }
if let output, output != "-", let stylesheet,
   URL(fileURLWithPath: output).standardizedFileURL == URL(fileURLWithPath: stylesheet).standardizedFileURL {
    fail("output and stylesheet must have different paths", code: 2)
}
do {
    let sourceHandle: FileHandle
    if let input, input != "-" { sourceHandle = try FileHandle(forReadingFrom: URL(fileURLWithPath: input)) }
    else { sourceHandle = .standardInput }
    var data = Data()
    while let chunk = try sourceHandle.read(upToCount: 8192), !chunk.isEmpty {
        guard chunk.count <= 65_536 - data.count else { fail("source byte limit exceeded", code: 4) }
        data.append(chunk)
    }
    if sourceHandle !== FileHandle.standardInput { try sourceHandle.close() }
    guard let source = String(data: data, encoding: .utf8) else { fail("input is not valid UTF-8", code: 2) }
    let engine = MathEngine()
    var options = MathCompileOptions()
    options.documentID = input ?? "stdin"
    let expression = try engine.compile(source, options: options)
    if command == "render" {
        let bytes: Data
        if format != "mathml" {
            var layout = MathLayoutOptions()
            if profile == "katex" { layout.profile = .kaTeXCompatible }
            switch format {
            case "svg": bytes = Data(try engine.svg(expression, options: layout).utf8)
            case "png": bytes = try engine.png(expression, options: layout)
            case "pdf": bytes = try engine.pdf(expression, options: layout)
            default: fail("output format is unavailable", code: 3)
            }
        } else {
            let result = try engine.presentationMathML(expression)
            bytes = Data(result.markup.utf8)
            for diagnostic in result.diagnostics { FileHandle.standardError.write(Data(("\(diagnostic.code.rawValue): \(diagnostic.message)\n").utf8)) }
            if let stylesheet { try Data(result.stylesheet.utf8).write(to: URL(fileURLWithPath: stylesheet), options: .atomic) }
            else if !result.stylesheet.isEmpty { FileHandle.standardError.write(Data("Presentation MathML has an associated stylesheet; use --stylesheet PATH to save it.\n".utf8)) }
        }
        if let output, output != "-" { try bytes.write(to: URL(fileURLWithPath: output), options: .atomic) }
        else { try FileHandle.standardOutput.write(contentsOf: bytes) }
    }
} catch let error as MathCompilationError {
    for diagnostic in error.diagnostics { FileHandle.standardError.write(Data(("\(diagnostic.code.rawValue): \(diagnostic.message)\n").utf8)) }
    exit(2)
} catch let error as MathOutputError {
    fail(error.message, code: error.kind == .failed ? 70 : 3)
} catch { fail(String(describing: error), code: 5) }
