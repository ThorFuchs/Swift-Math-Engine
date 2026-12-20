// Renders every corpus input through the public ODFEngine and writes one
// result line per (source, mode), for the ODF gate (odf.py). An accepted
// input carries its math element and StarMath text, its fidelity, the features it approximates and
// the SHA-256 of the element for the golden corpus (golden.py --target odf).
// Usage: ODFCoverageProbe <corpus.jsonl> <results.jsonl>
import Foundation
import SwiftMathDigest
import SwiftMathODF

struct Case: Decodable { let source: String; let modes: [String] }
struct Result: Encodable, Sendable {
    let source: String; let mode: String; let backend = "odf"; let ok: Bool; let stage: String?; let message: String?
    var digest: String? = nil; var body: String? = nil; var starMath: String? = nil; var fidelity: String? = nil; var approximations: [String]? = nil; var tag: String? = nil
}

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write(Data("usage: ODFCoverageProbe <corpus.jsonl> <results.jsonl>\n".utf8))
    exit(2)
}
var inputs: [(String, String)] = [], seen = Set<String>()
for line in try String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n") {
    let c = try JSONDecoder().decode(Case.self, from: Data(line.utf8))
    for mode in c.modes where seen.insert(mode + "\u{0}" + c.source).inserted { inputs.append((c.source, mode)) }
}

final class Results: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Result?]
    init(count: Int) { storage = .init(repeating: nil, count: count) }
    func set(_ i: Int, _ r: Result) { lock.lock(); storage[i] = r; lock.unlock() }
    var all: [Result] { storage.map { $0! } }
}

let engine = ODFEngine(), results = Results(count: inputs.count)
let snapshot = inputs
DispatchQueue.concurrentPerform(iterations: snapshot.count) { i in
    let (source, mode) = snapshot[i]
    do {
        let document = try engine.render(source, mode: mode == "display" ? .display : .inline)
        let features = Set(document.diagnostics.filter { $0.severity != .note }.compactMap(\.featureID)).sorted()
        results.set(i, Result(source: source, mode: mode, ok: true, stage: nil, message: nil,
                              digest: Digest.hex(Digest.sha256(Data((document.math + "\n\u{0}\n" + (document.tag ?? "")).utf8))),
                              body: document.math, starMath: document.starMath, fidelity: document.fidelity.rawValue, approximations: features, tag: document.tag))
    } catch let failure as FormulaFailure {
        results.set(i, Result(source: source, mode: mode, ok: false, stage: failure.stage.rawValue,
                              message: ([failure.message] + failure.diagnostics.map(\.message)).joined(separator: " | ")))
    } catch {
        results.set(i, Result(source: source, mode: mode, ok: false, stage: "error", message: String(describing: error)))
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
var out = Data()
for r in results.all { out += try encoder.encode(r); out += Data("\n".utf8) }
try out.write(to: URL(fileURLWithPath: args[2]))
