import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

// Pinned op.ts101–107 sends built-in name characters through mathsym;
// buildCommon.ts109–131 selects Main-Regular independently of mathit.
// This verifies logical Core/source intent, never native geometry or quality.
@Test func selectedSealKeepsBuiltinNamesUprightInsideMathit() throws {
    let registry = try RegistrySnapshot.operatorsAndDelimiters()
    #expect(registry.identity == (try RegistrySnapshot.operatorsAndDelimitersIdentity))
    #expect(registry.identity.digest.hex == "53d37d78be3be138bc3710e928828a7fb3be89a3e6ccb6a270ecf73d8d194e2f")
    let compiler = TeXCompiler(registry: registry), exporter = CoreExporter(registry: registry)
    for name in ["log", "inf"] {
        for mode in [MathMode.inline, .display] {
            for wrapped in [false, true] {
                let body = "\\" + name + "_a^b x"
                let source = wrapped ? "\\mathit{" + body + "}" : body
                let request = try CompileRequest(sources: .init(primary: .init(
                    key: .init(documentID: "B09.seal." + name + mode.rawValue + String(wrapped), revision: 1),
                    text: source, profile: .katex019)), registry: registry.identity, mode: mode)
                guard case .compiled(let document) = try compiler.compile(request),
                      case .exported(let core) = try exporter.export(document, target: .candidate2025) else {
                    Issue.record("Actual selected scoped-name source/Core rejected: \(source)")
                    continue
                }
                let op = try #require(document.draft.nodes.first { $0.operatorIntent != nil })
                #expect(op.operatorIntent?.definitionID == "\\" + name)
                #expect(op.operatorIntent?.definition?.kind == .builtInName)
                #expect(document.draft.nodes.filter { $0.fontScope == .textItalic }.count == (wrapped ? 1 : 0))
                for node in document.draft.nodes { try request.sources.validate(node.origin) }
                let xml = try XMLDocument(xmlString: core.markup)
                let label = try #require(try xml.nodes(forXPath: "//*[local-name()='mi'][text()='" + name + "']").first as? XMLElement)
                #expect(label.sm02Attribute(forName: "mathvariant")?.stringValue == "normal")
                // Reviewed A08 mathit{x} meaning is U+1D465 with effective normal
                // mathvariant; only the function label ignores the outer font.
                let variableText = wrapped ? "\u{1D465}" : "x"
                let variable = try #require(try xml.nodes(forXPath: "//*[local-name()='mi'][text()='" + variableText + "']").first as? XMLElement)
                #expect(variable.sm02Attribute(forName: "mathvariant")?.stringValue == (wrapped ? "normal" : nil))
                let attachment = name == "inf" && mode == .display ? "munderover" : "msubsup"
                #expect(try xml.nodes(forXPath: "//*[local-name()='" + attachment + "']").count == 1)
                #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == source)
                #expect(core.stylesheetRevision == "W10.B.Core.opdelim.v1" && core.css.isEmpty && core.resourceDependencies.isEmpty)
            }
        }
    }
}
