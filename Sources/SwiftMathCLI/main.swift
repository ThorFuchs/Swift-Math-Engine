import Foundation
import SwiftMathNative
import SwiftMathTypst
import SwiftMathOMML
import SwiftMathODF

// swift-math: check KaTeX input, or render it as MathML, Typst, OMML, ODF, SVG, PNG or PDF.
// The same FormulaRenderer draws with Core Text on Apple platforms and with
// FreeType, HarfBuzz and Cairo on Linux. Commands.swift lists the commands and options.

/// What a message on standard error is about, where the exit status alone does not say it.
enum FailureKind: String { case usage, source, inputOutput, unsupported, limit, drawing }
/// One line of `--diagnostics json`, with the members that jnc and mdc write.
struct DiagnosticLine: Encodable {
    let kind = "diagnostic", version = 1
    let code: String, severity: String, message: String
    /// First and past-the-end UTF-8 byte in the formula.
    var span: [Int]?
    /// The exit status, on a message that is not one of the formula's diagnostics.
    var status: Int32?
}

let arguments = Array(CommandLine.arguments.dropFirst())
// A wrong call is reported in the format it asks for.
let beforeOperands = arguments.prefix { $0 != "--" }
let diagnosticsAreJSON = beforeOperands.contains("--diagnostics=json")
    || zip(beforeOperands, beforeOperands.dropFirst()).contains { $0 == "--diagnostics" && $1 == "json" }

func writeError(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
func writeError(_ line: DiagnosticLine) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    if let data = try? encoder.encode(line) { writeError(String(decoding: data, as: UTF8.self)) }
}
@MainActor func fail(_ message: String, _ kind: FailureKind, _ status: ExitStatus) -> Never {
    if diagnosticsAreJSON {
        writeError(DiagnosticLine(code: kind.rawValue, severity: "error", message: message, status: status.rawValue))
    } else {
        writeError("swift-math: " + message)
    }
    exit(status.rawValue)
}
@MainActor func failUsage(_ message: String) -> Never { fail(message, .usage, .invalid) }
@MainActor func report(_ diagnostics: [Diagnostic]) {
    for d in diagnostics {
        let span = d.spans.first
        if diagnosticsAreJSON {
            writeError(DiagnosticLine(code: d.code.rawValue, severity: d.severity.rawValue, message: d.message,
                                      span: span.map { [Int($0.start), Int($0.end)] }))
        } else {
            writeError("\(d.severity.rawValue): \(d.code.rawValue)\(span.map { " at \($0.start)..<\($0.end)" } ?? ""): \(d.message)")
        }
    }
}
/// The status for a formula that failed: unsupported when the engine does not
/// support it, limit when it exceeds a budget, otherwise invalid.
func status(_ diagnostics: [Diagnostic]) -> ExitStatus {
    let codes = Set(diagnostics.filter { $0.severity == .error }.map(\.code))
    if codes.contains(.resourceExhausted) { return .limit }
    if !codes.isEmpty && codes.isSubset(of: [.unsupportedFeature, .missingGlyph]) { return .unsupported }
    return .invalid
}
/// A file error as a short reason, such as "no such file".
func reason(_ error: Error) -> String {
    let error = error as NSError
    if let posix = (error.userInfo[NSUnderlyingErrorKey] as? NSError).flatMap({ $0.domain == NSPOSIXErrorDomain ? $0 : nil }),
       let text = strerror(Int32(posix.code)) {
        return String(cString: text).lowercased()
    }
    switch error.code {
    case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return "no such file or directory"
    case NSFileReadNoPermissionError, NSFileWriteNoPermissionError: return "permission denied"
    default: return error.localizedDescription
    }
}
/// #rgb, #rrggbb or #rrggbbaa, with or without the #.
@MainActor func color(_ text: String, option: String) -> RGBAColor {
    var hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
    if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
    guard hex.count == 6 || hex.count == 8, hex.allSatisfy(\.isHexDigit), let value = UInt64(hex, radix: 16) else {
        failUsage("\(option) needs a colour such as #1f4e79, not \(text)")
    }
    let v = hex.count == 6 ? value << 8 | 0xff : value
    func c(_ shift: UInt64) -> Double { Double((v >> shift) & 0xff) / 255 }
    return RGBAColor(red: c(24), green: c(16), blue: c(8), alpha: c(0))
}
@MainActor func number(_ text: String, option: String) -> Double {
    guard let value = Double(text), value.isFinite else { failUsage("\(option) needs a number, not \(text)") }
    return value
}


if arguments.isEmpty { failUsage(contract.help) }
if ["help", "--help", "-h"].contains(arguments[0]) {
    guard arguments.count <= 2 else { failUsage("help takes one command") }
    if arguments.count == 2 {
        guard let command = contract.command(arguments[1]) else { failUsage("unknown command: \(arguments[1])") }
        print(contract.help(for: command), terminator: "")
    } else {
        print(contract.help, terminator: "")
    }
    exit(0)
}
let invocation: Invocation
do { invocation = try contract.parse(arguments[0] == "--version" ? ["version"] + arguments.dropFirst() : arguments) }
catch { failUsage("\(error); run swift-math help") }
if invocation.has("--help"), let command = contract.command(invocation.command) {
    print(contract.help(for: command), terminator: "")
    exit(0)
}
switch invocation.command {
case "version":
    if invocation.has("--json") {
        print(#"{"name":"\#(contract.name)","version":"\#(contract.version)","katexVersion":"\#(katexVersion)"}"#)
    } else {
        print("swift-math \(swiftMathVersion) (KaTeX \(katexVersion) input)")
    }
    exit(0)
case "capabilities":
    do { print(try contract.capabilities(), terminator: "") } catch { fail("\(error)", .inputOutput, .failure) }
    exit(0)
case "completions":
    print(invocation.operand.flatMap(contract.completions) ?? "", terminator: "")
    exit(0)
default: break
}

let isCheck = invocation.command == "check"
let input = invocation.operand, output = invocation.value("--output"), stylesheet = invocation.value("--stylesheet")
let display = invocation.has("--display"), provenance = invocation.has("--provenance")
let font: MathFont = switch invocation.value("--font") {
case "katex": .kaTeXFonts
case "plex": .ibmPlex
default: .stixTwo
}
@MainActor func number(_ option: String, default value: Double) -> Double {
    invocation.value(option).map { number($0, option: option) } ?? value
}
@MainActor func ems(_ option: String) -> Double? {
    invocation.value(option).map { text in
        guard let ems = Double(text), ems.isFinite, ems >= 0 else { failUsage("\(option) needs a number of ems, not \(text)") }
        return ems
    }
}
let size = number("--size", default: 20), padding = number("--padding", default: 2), scale = number("--scale", default: 2)
let foreground = invocation.value("--color").map { color($0, option: "--color") } ?? .black
let background = invocation.value("--background").map { color($0, option: "--background") } ?? .clear

var options = RenderOptions()
for macro in invocation.values("--macro") {
    guard let equals = macro.firstIndex(of: "="), equals != macro.startIndex else { failUsage("--macro needs NAME=BODY") }
    let name = String(macro[..<equals])
    guard options.macros.updateValue(String(macro[macro.index(after: equals)...]), forKey: name) == nil else {
        failUsage("duplicate macro \(name)")
    }
}
if invocation.has("--no-throw") { options.throwOnError = false }
if let text = invocation.value("--error-color") {
    // KaTeX's errorColor is a CSS colour: #rgb or #rrggbb.
    let hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
    guard [3, 6].contains(hex.count), hex.allSatisfy(\.isHexDigit) else {
        failUsage("--error-color needs #rgb or #rrggbb, not \(text)")
    }
    options.errorColor = "#" + hex
}
if invocation.has("--trust") { options.trust = .all }
if invocation.has("--color-is-text-color") { options.colorIsTextColor = true }
if invocation.has("--leqno") { options.leqno = true }
if invocation.has("--fleqn") { options.fleqn = true }
if let value = ems("--max-size") { options.maxSize = value }
if let value = ems("--min-rule-thickness") { options.minRuleThickness = value }
if let text = invocation.value("--max-expand") {
    if text == "Infinity" { options.maxExpand = nil }
    else if let limit = Int(text), limit >= 0 { options.maxExpand = limit }
    else { failUsage("--max-expand needs a count or Infinity, not \(text)") }
}
do { try options.validate() } catch let failure as FormulaFailure { failUsage(failure.message) } catch { failUsage("\(error)") }

/// The output format. `check` parses as MathML output does.
let format: String
if isCheck {
    format = "mathml"
} else {
    guard let given = invocation.value("--format") else { failUsage("render requires --format \(outputFormats.joined(separator: ", "))") }
    format = given
    if format != "mathml" && stylesheet != nil { failUsage("--stylesheet is only available for MathML") }
    if format != "mathml" && provenance { failUsage("--provenance is only available for MathML") }
    if !["typst", "omml", "odf"].contains(format) && invocation.has("--strict") {
        failUsage("--strict is only available for Typst, OMML and ODF")
    }
    if format != "typst" && invocation.has("--links") { failUsage("--links is only available for Typst") }
    if ["mathml", "typst", "omml", "odf"].contains(format) && drawingOptions.contains(where: { invocation.has($0.name) }) {
        failUsage("drawing options do not apply to \(["typst": "Typst", "omml": "OMML", "odf": "ODF"][format] ?? "MathML")")
    }
    if format != "png" && invocation.has("--scale") { failUsage("--scale is only available for PNG") }
    if format == "pdf" && invocation.has("--background") { failUsage("PDF output has no background") }
    if let output, output != "-", let stylesheet,
       URL(fileURLWithPath: output).standardizedFileURL == URL(fileURLWithPath: stylesheet).standardizedFileURL {
        failUsage("output and stylesheet must have different paths")
    }
}

let source: String
do {
    let handle: FileHandle
    if let input, input != "-" {
        do { handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: input)) }
        catch { fail("cannot read \(input): \(reason(error))", .inputOutput, .invalid) }
    } else { handle = .standardInput }
    var data = Data()
    while let chunk = try handle.read(upToCount: 8192), !chunk.isEmpty {
        guard chunk.count <= 65_536 - data.count else { fail("source byte limit exceeded (64 KiB)", .limit, .limit) }
        data.append(chunk)
    }
    if handle !== FileHandle.standardInput { try handle.close() }
    guard let text = String(data: data, encoding: .utf8) else { fail("input is not valid UTF-8", .source, .invalid) }
    // A trailing newline from a file or echo is not part of the formula,
    // nor is the carriage return of a Windows line end.
    var formula = Substring(text)
    if formula.hasSuffix("\n") { formula = formula.dropLast() }
    if formula.hasSuffix("\r") { formula = formula.dropLast() }
    source = String(formula)
} catch { fail("cannot read \(input ?? "standard input"): \(reason(error))", .inputOutput, .invalid) }

@MainActor func write(_ data: Data, to path: String? = output) {
    do {
        if let path, path != "-" { try data.write(to: URL(fileURLWithPath: path), options: .atomic) }
        else { try FileHandle.standardOutput.write(contentsOf: data) }
    } catch { fail("cannot write \(path.map { $0 == "-" ? "standard output" : $0 } ?? "standard output"): \(reason(error))", .inputOutput, .failure) }
}

/// Reports a failed render and exits with its status: 2 for a request or
/// source the command cannot use, 3 for a formula the engine cannot render,
/// 70 for a failure while drawing or writing.
@MainActor func exit(failing failure: FormulaFailure) -> Never {
    report(failure.diagnostics)
    switch failure.stage {
    case .request: failUsage(failure.message)
    case .source: if failure.diagnostics.isEmpty { fail(failure.message, .source, .invalid) }; exit(status(failure.diagnostics).rawValue)
    case .layout, .resources, .export: if failure.diagnostics.isEmpty { fail(failure.message, .unsupported, .unsupported) }; exit(ExitStatus.unsupported.rawValue)
    case .drawing, .output, .cancelled: fail(failure.message, .drawing, .failure)
    }
}

if format == "typst" {
    do {
        let document = try TypstEngine().render(source, mode: display ? .display : .inline, options: options,
                                                     policy: invocation.has("--strict") ? .strict : .approximate,
                                                     links: invocation.has("--links"))
        report(document.diagnostics)
        write(Data((document.markup + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, .drawing, .failure) }
}

if format == "omml" {
    do {
        let document = try OMMLEngine().render(source, mode: display ? .display : .inline, options: options,
                                               policy: invocation.has("--strict") ? .strict : .approximate)
        report(document.diagnostics)
        write(Data((document.element + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, .drawing, .failure) }
}

if format == "odf" {
    do {
        let document = try ODFEngine().render(source, mode: display ? .display : .inline, options: options,
                                               policy: invocation.has("--strict") ? .strict : .approximate)
        report(document.diagnostics)
        write(Data((document.math + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, .drawing, .failure) }
}

let outputFormat: OutputFormat
switch format {
case "svg": outputFormat = .svg(font)
case "png": outputFormat = .png(font, pixelsPerPoint: scale)
case "pdf": outputFormat = .pdf(font)
default: outputFormat = .presentationMathML(provenance: provenance)
}
let request = RenderRequest(tex: source, mode: display ? .display : .inline, output: outputFormat,
                            pointSize: size, padding: padding, foreground: foreground, background: background,
                            options: options, documentID: input ?? "stdin")
do {
    let result = try FormulaRenderer(textFallback: invocation.has("--no-system-fonts") ? .disabled : .systemFonts).render(request)
    report(result.diagnostics)
    if isCheck { exit(0) }
    if let stylesheet, let css = result.stylesheet { write(Data(css.utf8), to: stylesheet) }
    write(result.data)
} catch let failure as FormulaFailure {
    exit(failing: failure)
} catch { fail(error.localizedDescription, .drawing, .failure) }
