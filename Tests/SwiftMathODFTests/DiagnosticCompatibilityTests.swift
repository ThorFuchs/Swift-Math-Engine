import Foundation
import Testing
@testable import SwiftMathODF

/// Diagnostics stay readable across 1.x: values that 1.0.1 wrote decode
/// unchanged, and the new exporters write only components that 1.0 knows.
@Suite struct DiagnosticCompatibilityTests {
    /// The component values of 1.0.
    static let released: Set<String> = ["source", "notation", "resources", "layout", "drawing", "mathML", "typst"]

    @Test func diagnosticsWrittenBy101DecodeUnchanged() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/LegacyClient/diagnostics-1.0.1.json"))
        let diagnostics = try JSONDecoder().decode([Diagnostic].self, from: data)
        #expect(diagnostics.map(\.component) == [.source, .typst])
        #expect(diagnostics.map(\.code) == [.invalidSyntax, .fidelityLoss])
        #expect(diagnostics.last?.featureID == "typst.box.vphantom")
        let again = try JSONDecoder().decode([Diagnostic].self, from: JSONEncoder().encode(diagnostics))
        #expect(again == diagnostics)
    }

    @Test func odfDiagnosticsUseReleasedComponents() throws {
        let document = try engine.render(#"a\mathrlap{b}\!c"#)
        #expect(!document.diagnostics.isEmpty)
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(document.diagnostics)) as? [[String: Any]])
        for entry in object {
            #expect(Self.released.contains(entry["component"] as? String ?? ""))
        }
        do {
            _ = try engine.render(#"a\!b"#, policy: .strict)
            Issue.record("strict policy accepted an approximation")
        } catch let failure as FormulaFailure {
            #expect(failure.stage == .export)
            #expect(failure.diagnostics.allSatisfy { Self.released.contains($0.component.rawValue) })
        }
    }
}
