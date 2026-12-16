// Renders corpus inputs through the public FormulaRenderer as PDF, once with the
// KaTeX fonts, once with OpenType (STIX Two) and once with IBM Plex, and writes one result line per
// (source, mode, backend). An input that draws carries the SHA-256 of its display
// list's drawing fingerprint, for the golden corpus (golden.py). macOS only;
// driven by Tools/Coverage/native.py.
//
// Usage: NativeCoverageProbe <corpus.jsonl> <results.jsonl> <start> <count> [--serial]
//        NativeCoverageProbe --profile
//        NativeCoverageProbe --dump-measurements <out.json>
// Inputs are the unique (source, mode) pairs of the corpus in corpus order.
// With --serial, inputs run one at a time and each index is written to stderr
// before it starts, so that a crash can be attributed to its input.
import Foundation
import SwiftMathDigest
import SwiftMathModel
import SwiftMathNative

struct Case: Decodable { let source: String; let modes: [String] }
struct Result: Encodable, Sendable {
    let source: String; let mode: String; let backend: String
    let ok: Bool; let stage: String?; let message: String?; let milliseconds: Int
    var digest: String? = nil
    /// The compiler producer of the route that drew the input.
    var route: String? = nil
}

let args = CommandLine.arguments
if args.count == 2 && args[1] == "--profile" { try runProfile(); exit(0) }
if args.count == 3 && args[1] == "--dump-measurements" { try dumpMeasurements(to: args[2]); exit(0) }
guard args.count == 5 || (args.count == 6 && args[5] == "--serial"),
      let start = Int(args[3]), let count = Int(args[4]) else {
    FileHandle.standardError.write(Data("usage: NativeCoverageProbe <corpus.jsonl> <results.jsonl> <start> <count> [--serial]\n".utf8))
    exit(2)
}
let serial = args.count == 6
let decoder = JSONDecoder()
var all: [(String, String)] = [], seen = Set<String>()
for line in try String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n") {
    let c = try decoder.decode(Case.self, from: Data(line.utf8))
    for mode in c.modes where seen.insert(mode + "\u{0}" + c.source).inserted { all.append((c.source, mode)) }
}
let inputs = Array(all[min(start, all.count)..<min(start + count, all.count)])
let backends: [MathFont] = [.kaTeXFonts, .stixTwo, .ibmPlex]

final class Results: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Result?]
    init(count: Int) { storage = .init(repeating: nil, count: count) }
    func set(_ i: Int, _ r: Result) { lock.lock(); storage[i] = r; lock.unlock() }
    var all: [Result] { storage.map { $0! } }
}

func render(_ engine: FormulaRenderer, _ source: String, _ mode: String, _ backend: MathFont) -> Result {
    let start = DispatchTime.now()
    func ms() -> Int { Int((DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000) }
    let request = RenderRequest(tex: source, mode: mode == "display" ? .display : .inline, output: .pdf(backend))
    do {
        let result = try engine.render(request)
        let digest = result.nativeLayout.map { Digest.hex(Digest.sha256(Data($0.displayList.drawingFingerprint.utf8))) }
        return Result(source: source, mode: mode, backend: backend.rawValue, ok: true, stage: nil, message: nil,
                      milliseconds: ms(), digest: digest, route: result.compilerProducer)
    } catch let failure as FormulaFailure {
        return Result(source: source, mode: mode, backend: backend.rawValue, ok: false, stage: failure.stage.rawValue,
                      message: ([failure.message] + failure.diagnostics.map(\.message)).joined(separator: " | "), milliseconds: ms())
    } catch {
        return Result(source: source, mode: mode, backend: backend.rawValue, ok: false, stage: "error",
                      message: String(describing: error), milliseconds: ms())
    }
}

func probe() -> [Result] {
    let engine = FormulaRenderer(textFallback: .disabled), results = Results(count: inputs.count * backends.count)
    let work = { (i: Int) in
        let (source, mode) = inputs[i]
        for (b, backend) in backends.enumerated() { results.set(i * backends.count + b, render(engine, source, mode, backend)) }
    }
    if serial {
        for i in inputs.indices {
            FileHandle.standardError.write(Data("\(start + i)\n".utf8))
            work(i)
        }
    } else {
        DispatchQueue.concurrentPerform(iterations: inputs.count, execute: work)
    }
    return results.all
}

let results = probe()
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
var out = Data()
for r in results { out += try encoder.encode(r); out += Data("\n".utf8) }
try out.write(to: URL(fileURLWithPath: args[2]))
