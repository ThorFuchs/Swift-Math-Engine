// Lays out corpus inputs through the Linux FreeType engine with the KaTeX fonts,
// STIX Two and IBM Plex, and writes one result line per (source, mode, backend)
// in NativeCoverageProbe's format. An input that lays out carries the SHA-256 of
// its display list's drawing fingerprint, so golden.py can compare the Linux
// layouts with the golden corpus that the macOS gate records with Core Text.
//
// Usage: FreeTypeCoverageProbe <corpus.jsonl> <results.jsonl> [threads]
import Foundation
import SwiftMathDigest
import SwiftMathModel
import SwiftMathFreeType

struct Case: Decodable { let source: String; let modes: [String] }
struct Result: Encodable, Sendable {
    let source: String; let mode: String; let backend: String
    let ok: Bool; let stage: String?; let message: String?
    var digest: String? = nil
}

let args = CommandLine.arguments
guard args.count == 3 || args.count == 4 else {
    FileHandle.standardError.write(Data("usage: FreeTypeCoverageProbe <corpus.jsonl> <results.jsonl> [threads]\n".utf8))
    exit(2)
}
var inputs: [(String, String)] = [], seen = Set<String>()
for line in try String(contentsOfFile: args[1], encoding: .utf8).split(separator: "\n") {
    let c = try JSONDecoder().decode(Case.self, from: Data(line.utf8))
    for mode in c.modes where seen.insert(mode + "\u{0}" + c.source).inserted { inputs.append((c.source, mode)) }
}
let backends: [FreeTypeEngine.Backend] = [.kaTeXFonts, .openType, .ibmPlex]
let threads = args.count == 4 ? max(1, Int(args[3]) ?? 1) : ProcessInfo.processInfo.activeProcessorCount

final class Results: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Result?]
    init(count: Int) { storage = .init(repeating: nil, count: count) }
    func set(_ i: Int, _ r: Result) { lock.lock(); storage[i] = r; lock.unlock() }
    var all: [Result] { storage.map { $0! } }
}
let results = Results(count: inputs.count * backends.count)
let all = inputs
DispatchQueue.concurrentPerform(iterations: threads) { worker in
    // Each worker owns its engine: font owners are bound to their thread.
    guard let engine = try? FreeTypeEngine() else { fatalError("FreeType engine unavailable") }
    var i = worker
    while i < all.count {
        let (source, mode) = all[i]
        for (b, backend) in backends.enumerated() {
            let result: Result
            do {
                let layout = try engine.layout(source, mode: mode == "display" ? .display : .inline, backend: backend)
                result = Result(source: source, mode: mode, backend: backend.rawValue, ok: true, stage: nil, message: nil,
                                digest: Digest.hex(Digest.sha256(Data(layout.displayList.drawingFingerprint.utf8))))
            } catch let failure as FreeTypeEngine.Failure {
                result = Result(source: source, mode: mode, backend: backend.rawValue, ok: false, stage: failure.stage.rawValue,
                                message: ([failure.message] + failure.diagnostics.map(\.message)).joined(separator: " | "))
            } catch {
                result = Result(source: source, mode: mode, backend: backend.rawValue, ok: false, stage: "error",
                                message: String(describing: error))
            }
            results.set(i * backends.count + b, result)
        }
        i += threads
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
var out = Data()
for r in results.all { out.append(try encoder.encode(r)); out.append(0x0a) }
try out.write(to: URL(fileURLWithPath: args[2]))
