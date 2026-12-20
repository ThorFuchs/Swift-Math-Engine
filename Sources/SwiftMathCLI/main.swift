import Foundation
import SwiftMathNative
import SwiftMathTypst
import SwiftMathOMML
import SwiftMathODF

// swift-math: check KaTeX input, or render it as MathML, Typst, OMML, ODF, SVG, PNG or PDF.
// The same FormulaRenderer draws with Core Text on Apple platforms and with
// FreeType, HarfBuzz and Cairo on Linux.

let usage = """
usage: swift-math check [FILE|-] [KaTeX options]
       swift-math render [FILE|-] --format mathml|typst|omml|odf|svg|png|pdf [options]
       swift-math version | --version
       swift-math help | --help

  --display            display style instead of inline
  --macro NAME=BODY    a macro for the formula, as KaTeX's macros option,
                       e.g. '\\RR=\\mathbb{R}'; may be repeated
  --no-throw           draw a formula that does not parse as its source
                       text in the error colour instead of failing
  --error-color COLOR  error colour, #rgb or #rrggbb (default #cc0000)
  --provenance         MathML: keep the source span of every element
  --strict             Typst, OMML, ODF: fail when the formula has no exact form
  --links              Typst: write \\href and \\url as Typst links
  --trust              let \\href, \\url and the \\html commands take effect
  --color-is-text-color  \\color takes an argument, as \\textcolor does
  --max-size EMS       cap every size written in the source at EMS ems
  --min-rule-thickness EMS  least thickness of bars, lines and borders
  --max-expand N       at most N macro expansions (default 1000), or
                       'Infinity' for no limit beyond the budgets
  --leqno              equation numbers and tags on the left
  --fleqn              a tagged display formula flush left
  --font NAME          katex, stix (default) or plex
  --size POINTS        nominal size, 1 to 512 (default 20)
  --padding POINTS     space around the formula (default 2)
  --scale N            PNG pixels per point, up to 8 (default 2)
  --color COLOR        foreground colour, #rgb, #rrggbb or #rrggbbaa
                       (default #000000)
  --background COLOR   PNG and SVG background (default transparent)
  --no-system-fonts    fail on text characters the font lacks instead of
                       drawing them with an installed font
  -o, --output PATH    write here instead of standard output
  --stylesheet PATH    save the stylesheet that goes with MathML

check takes the options up to --fleqn; render takes them all.

Exit status: 0 success, 2 usage error or invalid formula, 3 formula the
engine does not support, 4 input or budget limit, 70 drawing or output failure.
"""

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data(("swift-math: " + message + "\n").utf8))
    exit(code)
}
/// The status for a formula that failed: 3 when the engine does not support
/// it, 4 when it exceeds a budget, otherwise 2.
func status(_ diagnostics: [Diagnostic]) -> Int32 {
    let codes = Set(diagnostics.filter { $0.severity == .error }.map(\.code))
    if codes.contains(.resourceExhausted) { return 4 }
    if !codes.isEmpty && codes.isSubset(of: [.unsupportedFeature, .missingGlyph]) { return 3 }
    return 2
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
func report(_ diagnostics: [Diagnostic]) {
    for d in diagnostics {
        let at = d.spans.first.map { " at \($0.start)..<\($0.end)" } ?? ""
        FileHandle.standardError.write(Data("\(d.severity.rawValue): \(d.code.rawValue)\(at): \(d.message)\n".utf8))
    }
}
/// #rgb, #rrggbb or #rrggbbaa, with or without the #.
func color(_ text: String, option: String) -> RGBAColor {
    var hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
    if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
    guard hex.count == 6 || hex.count == 8, hex.allSatisfy(\.isHexDigit), let value = UInt64(hex, radix: 16) else {
        fail("\(option) needs a colour such as #1f4e79, not \(text)", code: 2)
    }
    let v = hex.count == 6 ? value << 8 | 0xff : value
    func c(_ shift: UInt64) -> Double { Double((v >> shift) & 0xff) / 255 }
    return RGBAColor(red: c(24), green: c(16), blue: c(8), alpha: c(0))
}
func number(_ text: String, option: String) -> Double {
    guard let value = Double(text), value.isFinite else { fail("\(option) needs a number, not \(text)", code: 2) }
    return value
}

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else { fail(usage, code: 2) }
switch command {
case "version", "--version":
    guard args.count == 1 else { fail("version takes no arguments", code: 2) }
    print("swift-math \(swiftMathVersion) (KaTeX \(katexVersion) input)")
    exit(0)
case "help", "--help", "-h":
    print(usage); exit(0)
case "check", "render": break
default: fail("unknown command: \(command); run swift-math help", code: 2)
}

var input: String?, output: String?, format: String?, stylesheet: String?
var display = false, provenance = false, systemFonts = true, font = MathFont.stixTwo, size = 20.0, padding = 2.0, scale = 2.0
var foreground = RGBAColor.black, background = RGBAColor.clear
var renderOptions = Set<String>()
var options = RenderOptions()
var index = 1
while index < args.count {
    let arg = args[index]
    func value() -> String {
        index += 1
        guard index < args.count else { fail("missing value for \(arg)", code: 2) }
        guard renderOptions.insert(arg == "-o" ? "--output" : arg).inserted else { fail("duplicate \(arg)", code: 2) }
        return args[index]
    }
    switch arg {
    case "--display": display = true
    case "--macro":
        index += 1
        guard index < args.count else { fail("missing value for --macro", code: 2) }
        guard let equals = args[index].firstIndex(of: "="), equals != args[index].startIndex else {
            fail("--macro needs NAME=BODY", code: 2)
        }
        let name = String(args[index][..<equals])
        guard options.macros.updateValue(String(args[index][args[index].index(after: equals)...]), forKey: name) == nil else {
            fail("duplicate macro \(name)", code: 2)
        }
    case "--no-throw": options.throwOnError = false; renderOptions.insert(arg)
    case "--error-color":
        // KaTeX's errorColor is a CSS colour: #rgb or #rrggbb.
        let text = value(), hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard [3, 6].contains(hex.count), hex.allSatisfy(\.isHexDigit) else {
            fail("--error-color needs #rgb or #rrggbb, not \(text)", code: 2)
        }
        options.errorColor = "#" + hex
    case "--provenance": provenance = true; renderOptions.insert(arg)
    case "--strict", "--links": renderOptions.insert(arg)
    case "--trust": options.trust = .all; renderOptions.insert(arg)
    case "--color-is-text-color": options.colorIsTextColor = true; renderOptions.insert(arg)
    case "--leqno": options.leqno = true; renderOptions.insert(arg)
    case "--fleqn": options.fleqn = true; renderOptions.insert(arg)
    case "--max-size", "--min-rule-thickness":
        let text = value()
        guard let ems = Double(text), ems.isFinite, ems >= 0 else { fail("\(arg) needs a number of ems, not \(text)", code: 2) }
        if arg == "--max-size" { options.maxSize = ems } else { options.minRuleThickness = ems }
    case "--max-expand":
        let text = value()
        if text == "Infinity" { options.maxExpand = nil }
        else if let limit = Int(text), limit >= 0 { options.maxExpand = limit }
        else { fail("--max-expand needs a count or Infinity, not \(text)", code: 2) }
    case "--format": format = value()
    case "-o", "--output": output = value()
    case "--stylesheet": stylesheet = value()
    case "--font":
        switch value() {
        case "katex": font = .kaTeXFonts
        case "stix": font = .stixTwo
        case "plex": font = .ibmPlex
        case let other: fail("unknown font: \(other); use katex, stix or plex", code: 2)
        }
    case "--size": size = number(value(), option: arg)
    case "--padding": padding = number(value(), option: arg)
    case "--no-system-fonts": systemFonts = false; renderOptions.insert(arg)
    case "--scale": scale = number(value(), option: arg)
    case "--color": foreground = color(value(), option: arg)
    case "--background": background = color(value(), option: arg)
    default:
        if arg.hasPrefix("-") && arg != "-" { fail("unknown option: \(arg); run swift-math help", code: 2) }
        guard input == nil else { fail("multiple input files", code: 2) }
        input = arg
    }
    index += 1
}

// check parses as render does, so it takes KaTeX's options; the others choose an output.
let outputOptions: Set<String> = ["--format", "--output", "--stylesheet", "--provenance", "--strict", "--links",
                                  "--font", "--size", "--padding", "--scale", "--color", "--background", "--no-system-fonts"]
if command == "check", let option = renderOptions.intersection(outputOptions).sorted().first {
    fail("check does not take \(option), which chooses an output", code: 2)
}
do { try options.validate() } catch let failure as FormulaFailure { fail(failure.message, code: 2) } catch { fail("\(error)", code: 2) }
if command == "render" {
    guard let format else { fail("render requires --format mathml, typst, omml, odf, svg, png or pdf", code: 2) }
    guard ["mathml", "typst", "omml", "odf", "svg", "png", "pdf"].contains(format) else { fail("unknown output format: \(format)", code: 2) }
    if format != "mathml" && stylesheet != nil { fail("--stylesheet is only available for MathML", code: 2) }
    if format != "mathml" && provenance { fail("--provenance is only available for MathML", code: 2) }
    if !["typst", "omml", "odf"].contains(format) && renderOptions.contains("--strict") {
        fail("--strict is only available for Typst, OMML and ODF", code: 2)
    }
    if format != "typst" && renderOptions.contains("--links") { fail("--links is only available for Typst", code: 2) }
    if ["mathml", "typst", "omml", "odf"].contains(format)
        && !renderOptions.isDisjoint(with: ["--font", "--size", "--padding", "--scale", "--color", "--background", "--no-system-fonts"]) {
        fail("drawing options do not apply to \(["typst": "Typst", "omml": "OMML", "odf": "ODF"][format] ?? "MathML")", code: 2)
    }
    if format != "png" && renderOptions.contains("--scale") { fail("--scale is only available for PNG", code: 2) }
    if format == "pdf" && renderOptions.contains("--background") { fail("PDF output has no background", code: 2) }
    if let output, output != "-", let stylesheet,
       URL(fileURLWithPath: output).standardizedFileURL == URL(fileURLWithPath: stylesheet).standardizedFileURL {
        fail("output and stylesheet must have different paths", code: 2)
    }
}

let source: String
do {
    let handle: FileHandle
    if let input, input != "-" {
        do { handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: input)) }
        catch { fail("cannot read \(input): \(reason(error))", code: 2) }
    } else { handle = .standardInput }
    var data = Data()
    while let chunk = try handle.read(upToCount: 8192), !chunk.isEmpty {
        guard chunk.count <= 65_536 - data.count else { fail("source byte limit exceeded (64 KiB)", code: 4) }
        data.append(chunk)
    }
    if handle !== FileHandle.standardInput { try handle.close() }
    guard let text = String(data: data, encoding: .utf8) else { fail("input is not valid UTF-8", code: 2) }
    // A trailing newline from a file or echo is not part of the formula,
    // nor is the carriage return of a Windows line end.
    var formula = Substring(text)
    if formula.hasSuffix("\n") { formula = formula.dropLast() }
    if formula.hasSuffix("\r") { formula = formula.dropLast() }
    source = String(formula)
} catch { fail("cannot read \(input ?? "standard input"): \(reason(error))", code: 2) }

@MainActor func write(_ data: Data, to path: String? = output) {
    do {
        if let path, path != "-" { try data.write(to: URL(fileURLWithPath: path), options: .atomic) }
        else { try FileHandle.standardOutput.write(contentsOf: data) }
    } catch { fail("cannot write \(path.map { $0 == "-" ? "standard output" : $0 } ?? "standard output"): \(reason(error))", code: 70) }
}

/// Reports a failed render and exits with its status: 2 for a request or
/// source the command cannot use, 3 for a formula the engine cannot render,
/// 70 for a failure while drawing or writing.
func exit(failing failure: FormulaFailure) -> Never {
    report(failure.diagnostics)
    switch failure.stage {
    case .request: fail(failure.message, code: 2)
    case .source: if failure.diagnostics.isEmpty { fail(failure.message, code: 2) }; exit(status(failure.diagnostics))
    case .layout, .resources, .export: if failure.diagnostics.isEmpty { fail(failure.message, code: 3) }; exit(3)
    case .drawing, .output, .cancelled: fail(failure.message, code: 70)
    }
}

if command == "render" && format == "typst" {
    do {
        let document = try TypstEngine().render(source, mode: display ? .display : .inline, options: options,
                                                     policy: renderOptions.contains("--strict") ? .strict : .approximate,
                                                     links: renderOptions.contains("--links"))
        report(document.diagnostics)
        write(Data((document.markup + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, code: 70) }
}

if command == "render" && format == "omml" {
    do {
        let document = try OMMLEngine().render(source, mode: display ? .display : .inline, options: options,
                                               policy: renderOptions.contains("--strict") ? .strict : .approximate)
        report(document.diagnostics)
        write(Data((document.element + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, code: 70) }
}

if command == "render" && format == "odf" {
    do {
        let document = try ODFEngine().render(source, mode: display ? .display : .inline, options: options,
                                               policy: renderOptions.contains("--strict") ? .strict : .approximate)
        report(document.diagnostics)
        write(Data((document.math + "\n").utf8))
        exit(0)
    } catch let failure as FormulaFailure {
        exit(failing: failure)
    } catch { fail(error.localizedDescription, code: 70) }
}

let outputFormat: OutputFormat
switch command == "check" ? "mathml" : format ?? "mathml" {
case "svg": outputFormat = .svg(font)
case "png": outputFormat = .png(font, pixelsPerPoint: scale)
case "pdf": outputFormat = .pdf(font)
default: outputFormat = .presentationMathML(provenance: provenance)
}
let request = RenderRequest(tex: source, mode: display ? .display : .inline, output: outputFormat,
                            pointSize: size, padding: padding, foreground: foreground, background: background,
                            options: options, documentID: input ?? "stdin")
do {
    let result = try FormulaRenderer(textFallback: systemFonts ? .systemFonts : .disabled).render(request)
    report(result.diagnostics)
    if command == "check" { exit(0) }
    if let stylesheet, let css = result.stylesheet { write(Data(css.utf8), to: stylesheet) }
    write(result.data)
} catch let failure as FormulaFailure {
    exit(failing: failure)
} catch { fail(error.localizedDescription, code: 70) }
