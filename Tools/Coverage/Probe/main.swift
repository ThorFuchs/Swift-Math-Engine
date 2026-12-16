// Renders every corpus input through the public MathMLEngine and writes one
// result line per (source, mode). An accepted input carries the SHA-256 of its
// markup and stylesheet, for the golden corpus (golden.py). An input that
// renders but reports diagnostics counts as failed (stage "diagnostics").
// Usage: CoverageProbe <corpus.jsonl> <results.jsonl>
import Foundation
import SwiftMathDigest
import SwiftMathML

struct Case: Decodable { let source: String; let modes: [String] }
struct Result: Encodable, Sendable { let source: String; let mode: String; let ok: Bool; let stage: String?; let message: String?; let milliseconds: Int; var digest: String? = nil; var markup: String? = nil }

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write(Data("usage: CoverageProbe <corpus.jsonl> <results.jsonl>\n".utf8))
    exit(2)
}
let decoder = JSONDecoder()
var inputs: [(String, String)] = [], seen = Set<String>()
for line in try String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n") {
    let c = try decoder.decode(Case.self, from: Data(line.utf8))
    for mode in c.modes where seen.insert(mode + "\u{0}" + c.source).inserted { inputs.append((c.source, mode)) }
}

final class Results: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Result?]
    init(count: Int) { storage = .init(repeating: nil, count: count) }
    func set(_ i: Int, _ r: Result) { lock.lock(); storage[i] = r; lock.unlock() }
    var all: [Result] { storage.map { $0! } }
}

func probe(_ inputs: [(String, String)]) -> [Result] {
    let engine = MathMLEngine(), results = Results(count: inputs.count)
    DispatchQueue.concurrentPerform(iterations: inputs.count) { i in
        let (source, mode) = inputs[i]
        let start = DispatchTime.now()
        func ms() -> Int { Int((DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000) }
        do {
            let document = try engine.render(source, mode: mode == "display" ? .display : .inline)
            // A formula that renders has nothing to report; any diagnostic on
            // an accepted input reaches users, so it counts as a failure.
            guard document.diagnostics.isEmpty else {
                return results.set(i, Result(source: source, mode: mode, ok: false, stage: "diagnostics",
                                             message: document.diagnostics.map(\.message).joined(separator: " | "), milliseconds: ms()))
            }
            let digest = Digest.hex(Digest.sha256(Data((document.markup + "\n\u{0}\n" + document.stylesheet).utf8)))
            results.set(i, Result(source: source, mode: mode, ok: true, stage: nil, message: nil, milliseconds: ms(), digest: digest, markup: ProcessInfo.processInfo.environment["SM_DUMP"] == nil ? nil : document.markup + "\n--css--\n" + document.stylesheet))
        } catch let failure as FormulaFailure {
            results.set(i, Result(source: source, mode: mode, ok: false, stage: failure.stage.rawValue,
                                      message: ([failure.message] + failure.diagnostics.map(\.message)).joined(separator: " | "), milliseconds: ms()))
        } catch {
            results.set(i, Result(source: source, mode: mode, ok: false, stage: "error", message: String(describing: error), milliseconds: ms()))
        }
    }
    return results.all
}

let results = probe(inputs)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
var out = Data()
for r in results { out += try encoder.encode(r); out += Data("\n".utf8) }
try out.write(to: URL(fileURLWithPath: args[2]))
