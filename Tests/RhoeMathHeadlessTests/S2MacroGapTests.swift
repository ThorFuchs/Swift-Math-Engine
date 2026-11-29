import Foundation
import Testing
import RhoeMathHeadless

private struct MacroProbeFile: Decodable {
    struct Case: Decodable {
        let id, source, input, expectedCurrentHeadless: String
    }
    let cases: [Case]
}

@Test func headlessS2MacroGapMatrixAndSameEngineRecovery() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let cases = try JSONDecoder().decode(MacroProbeFile.self,
        from: Data(contentsOf: root.appendingPathComponent("Specs/RC1/S2/MACRO_CASES.json"))).cases
    let engine = HeadlessEngine()
    var rows: [[String: Any]] = []
    for item in cases {
        let input: HeadlessInput = item.input == "mixed" ? .mixedText : .math
        let request = HeadlessRequest(source: item.source, documentID: "s2-macro-" + item.id,
                                      revision: 1, input: input, output: .presentationMathML)
        do {
            let result = try engine.render(request)
            #expect(item.expectedCurrentHeadless == "compiled", "Unexpectedly compiled \(item.id)")
            rows.append(["id": item.id, "source": item.source, "input": item.input, "status": "compiled",
                         "profile": result.sourceProfile.rawValue, "registry": result.registry.revision,
                         "registrySHA256": result.registry.digest.hex, "compiler": result.compilerProducer,
                         "mathMLProducer": result.mathMLProducer as Any? ?? NSNull(),
                         "mathMLTarget": result.mathMLTarget?.rawValue as Any? ?? NSNull(),
                         "markup": String(decoding: result.data, as: UTF8.self)])
        } catch let failure as HeadlessFailure {
            #expect(item.expectedCurrentHeadless == "rejected", "Unexpected rejection of \(item.id)")
            #expect(failure.stage == .source && !failure.diagnostics.isEmpty)
            let diagnostics: [[String: Any]] = failure.diagnostics.map { diagnostic in
                ["code": diagnostic.code.rawValue, "severity": diagnostic.severity.rawValue,
                 "backend": diagnostic.backend.rawValue, "sourceProfile": diagnostic.sourceProfile.rawValue,
                 "message": diagnostic.message, "spans": diagnostic.spans.map {
                    ["documentID": $0.source.documentID, "revision": $0.source.revision,
                     "start": $0.start, "end": $0.end] as [String: Any]
                 }]
            }
            let recovered = try engine.render(.init(source: "x+1", documentID: "recovery-" + item.id,
                                                   revision: 1, output: .presentationMathML))
            #expect(!recovered.data.isEmpty && recovered.sourceDocument.text == "x+1")
            rows.append(["id": item.id, "source": item.source, "input": item.input, "status": "rejected",
                         "stage": failure.stage.rawValue, "message": failure.message,
                         "diagnostics": diagnostics, "sameEngineRecovery": "compiled"])
        }
    }
    #expect(rows.count == cases.count)
    let output = try JSONSerialization.data(withJSONObject: ["kind": "RC1.S2.MacroPublicObserved.v1", "rows": rows],
                                             options: [.prettyPrinted, .sortedKeys])
    if let path = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_ARTIFACT_DIR"] {
        try output.write(to: URL(fileURLWithPath: path).appendingPathComponent("macro-observed.json"), options: .withoutOverwriting)
    }
}
