import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if os(Linux)
import Crypto
#else
import CryptoKit
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
@testable import SwiftMathMathML


// W24 tests are authored against E686c707d1. They require B's actual selected
// compiler and a fresh E window; no fixed tree is counted as source acceptance.
private enum M13Contract {
    static let cssSHA256 = "f2a89053b5e44837dae244f2c66257be95fc89f9e63cd7bd0120758ce07340c6"
    struct Run {
        let registry: RegistrySnapshot
        let compiler: TeXCompiler
        let exporter: CoreExporter
        let directory: URL
        let sourcePrefix: String
        let countTag: String
        var sourceCalls = 0
        var coreCalls = 0

        init(_ label: String, evidenceRoot: URL? = nil, sourcePrefix: String = "M13.",
             countTag: String = "M13_METHOD_COUNTS", presentationPolicy: CorePresentationPolicy = .released) throws {
            registry = try .w24EverydaySource()
            compiler = TeXCompiler(registry: registry)
            exporter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle, presentationPolicy: presentationPolicy)
            self.sourcePrefix = sourcePrefix
            self.countTag = countTag
            let parent = evidenceRoot ?? ProcessInfo.processInfo.environment["RHOE_M13_EVIDENCE_ROOT"].map { URL(fileURLWithPath: $0) }
                ?? M12Contract.root.appendingPathComponent("Research/MathML/M12/W24/Runtime")
            directory = parent.appendingPathComponent(label + "-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        mutating func compile(_ text: String, mode: MathMode = .display, stem: String) throws -> ValidatedNotationDocument {
            guard compiler.producerRevision == W24Contract.compilerProducer else {
                throw ContractError.invalid("M13 requires the actual released W24 compiler; candidate source is not an executed call")
            }
            let request = try CompileRequest(sources: .init(primary: .init(
                key: .init(documentID: sourcePrefix + stem, revision: 1), text: text, profile: W24Contract.sourceProfile)),
                registry: registry.identity, mode: mode)
            try InspectionEncoding.encode(request).write(to: directory.appendingPathComponent(stem + ".REQUEST.json"), options: .withoutOverwriting)
            sourceCalls += 1
            let result: CompileOutcome
            do { result = try compiler.compile(request) }
            catch {
                try saveThrown(error, stem: stem, stage: "source")
                throw error
            }
            try InspectionEncoding.encode(result).write(to: directory.appendingPathComponent(stem + ".SOURCE.json"), options: .withoutOverwriting)
            guard case .compiled(let document) = result else {
                throw ContractError.invalid("M13 source did not compile; exact actual outcome retained")
            }
            #expect(document.schemaVersion == W24Contract.notationSchemaVersion)
            #expect(document.draft.registry == registry.identity && document.draft.sources == request.sources)
            return document
        }
        mutating func export(_ document: ValidatedNotationDocument, using selected: CoreExporter? = nil, target: CoreTarget = .presentationW23,
                             stem: String) throws -> CoreExportOutcome {
            try InspectionEncoding.encode(document).write(to: directory.appendingPathComponent(stem + ".CORE-INPUT.json"), options: .withoutOverwriting)
            let preentry: [String: Any] = ["target": target.rawValue,
                "inputSHA256": M12Contract.sha(try InspectionEncoding.encode(document)),
                "outputProducer": (selected ?? exporter).producerRevision(for: target) ?? "unavailable"]
            try JSONSerialization.data(withJSONObject: preentry, options: [.sortedKeys])
                .write(to: directory.appendingPathComponent(stem + ".CORE-PREENTRY.json"), options: .withoutOverwriting)
            coreCalls += 1
            let outcome: CoreExportOutcome
            do { outcome = try (selected ?? exporter).export(document, target: target) }
            catch {
                try saveThrown(error, stem: stem, stage: "Core")
                throw error
            }
            _ = try M12Contract.save(outcome, to: directory, name: stem + ".CORE.json")
            return outcome
        }
        private func saveThrown(_ error: any Error, stem: String, stage: String) throws {
            let value: [String: Any] = ["stage": stage, "thrown": String(describing: error),
                "sourceCalls": sourceCalls, "CoreCalls": coreCalls, "browserRuns": 0, "nativeRuns": 0]
            try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
                .write(to: directory.appendingPathComponent(stem + ".THROWN.json"), options: .withoutOverwriting)
        }
        func finish() throws {
            let counts: [String: Any] = ["sourceCalls": sourceCalls, "CoreCalls": coreCalls,
                "browserRuns": 0, "nativeRuns": 0, "frameworkAssertionsAreSeparate": true,
                "policyRevision": exporter.producerRevision,
                "registrySHA256": W24Contract.registryDigest, "evidenceDirectory": directory.path]
            let data = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
            try data.write(to: directory.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
            print(countTag + "=" + String(decoding: data, as: UTF8.self))
        }
    }
}

@Test func m13W24ActualRelationsRetainCanonicalMeaningAndRefuseOldTargets() throws {
    var run = try M13Contract.Run("relations")
    let exactCSS = try String(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/W24/Policy03/presentation.css"), encoding: .utf8)
    #expect(CoreExporter.presentationW24Revision == "W24.M13.presentation.v3")
    #expect(M12Contract.sha(Data(exactCSS.utf8)) == M13Contract.cssSHA256)
    #expect(run.exporter.producerRevision == CoreExporter.presentationW24Revision)
    #expect(run.exporter.producerRevision(for: .candidate2025) == nil)
    #expect(run.exporter.producerRevision(for: .convergenceW19) == nil)
    for (index, spelling) in RelationBuiltinDefinition.names.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "relation-\(index)-\(mode.rawValue)"
            let document = try run.compile(spelling, mode: mode, stem: stem)
            let relation = try #require(document.draft.nodes.first { $0.negatedRelationIntent != nil })
            let definition = try RelationBuiltinDefinition(macroName: spelling)
            #expect(relation.origin.expansions.filter { $0.relationDefinition != nil }.count == 1)
            #expect(relation.negatedRelationIntent?.kind == definition.kind)
            let bundle = try M12Contract.exported(run.export(document, stem: stem))
            #expect(bundle.notation == document && bundle.css == exactCSS && bundle.resourceDependencies.isEmpty)
            #expect(bundle.stylesheetRevision == CoreExporter.presentationW24Revision)
            let xml = try XMLDocument(xmlString: bundle.markup)
            #expect(try xml.nodes(forXPath: "/*/@data-rhoe-presentation").first?.stringValue == CoreExporter.presentationW24Revision)
            let token = try #require(xml.nodes(forXPath: "//*[@data-node='\(relation.id.rawValue)']").first as? XMLElement)
            #expect(token.name == "mo" && token.stringValue == definition.logicalText)
            #expect(token.sm02Attribute(forName: "data-rhoe-relation-kind")?.stringValue == definition.kind.rawValue)
            #expect(token.sm02Attribute(forName: "data-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(relation.origin), as: UTF8.self))
            #expect(!bundle.markup.contains("&#x338;"))
            for target in [CoreTarget.candidate2025, .convergenceW19] {
                guard case .unsupported = try run.export(document, target: target, stem: stem + "-" + target.classification.rawValue + "-" + (target == .candidate2025 ? "candidate" : "convergence")) else {
                    throw ContractError.invalid("Old target accepted new W24 source")
                }
            }
        }
    }
    try run.finish()
}

@Test func m13W24BuiltinLabelsFollowActualScopeAndRestoreSiblings() throws {
    var run = try M13Contract.Run("labels")
    let boldSin = "\u{1D42C}\u{1D422}\u{1D427}"
    let boldCos = "\u{1D41C}\u{1D428}\u{1D42C}"
    let boldPr = "\u{1D40F}\u{1D42B}"
    let controls: [(String, [String])] = [
        (#"\sin x"#, ["sin"]),
        (#"\boldsymbol{\sin x}"#, [boldSin]),
        (#"\mathit{\sin x}"#, ["sin"]),
        (#"\boldsymbol{\mathrm{\sin x}}"#, ["sin"]),
        (#"\boldsymbol{{\scriptstyle\sin x}}"#, [boldSin]),
        (#"\boldsymbol{\sin x+\mathrm{\cos x}}"#, [boldSin, "cos"]),
        (#"\boldsymbol{\mathrm{\sin x}+\cos x}"#, ["sin", boldCos]),
        (#"\boldsymbol{\sin x+\begin{matrix}\sin x&\boldsymbol{\cos x}\\\mathrm{\lim x}&\cos x\end{matrix}+\sin x}"#,
         [boldSin, "sin", boldCos, "lim", "cos", boldSin]),
        (#"\boldsymbol{\Pr A}"#, [boldPr])
    ]
    for (index, control) in controls.enumerated() {
        let stem = "labels-\(index)"
        let document = try run.compile(control.0, stem: stem)
        let bundle = try M12Contract.exported(run.export(document, stem: stem))
        let xml = try XMLDocument(xmlString: bundle.markup)
        let operators = try M12Contract.notationPreorder(document).filter { $0.operatorIntent?.definition?.kind == .builtInName }
        #expect(operators.count == control.1.count)
        var labels: [String] = []
        for node in operators {
            let label = try #require(xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']/*[local-name()='mi']").first as? XMLElement)
            labels.append(label.stringValue ?? "<missing>")
            #expect(label.sm02Attribute(forName: "mathvariant")?.stringValue == "normal")
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']/*[local-name()='mo']").first?.stringValue == "\u{2061}")
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']/@data-origin").first?.stringValue == String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self))
        }
        #expect(labels == control.1)
        #expect(!bundle.markup.contains("mathvariant=\"bold\""))
    }
    try run.finish()
}

@Test func m13W24AlphaGlueAndStructuredOperatorNamesKeepLogicalOwners() throws {
    var run = try M13Contract.Run("logical-controls")
    for (index, text) in ["𝛼", #"\mathnormal{𝛼}"#, #"a\,b"#, #"\operatorname{a-b*}"#].enumerated() {
        let stem = "logical-\(index)"
        let document = try run.compile(text, stem: stem)
        let bundle = try M12Contract.exported(run.export(document, stem: stem))
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(bundle.notation == document)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == text)
        if index < 2 {
            let atom = try #require(document.draft.nodes.first { $0.fontRecipe?.id == W24Contract.intrinsicAlphaRecipeID })
            let span = try #require(atom.origin.spans.first)
            #expect(try document.draft.sources.primary.slice(span).utf8.elementsEqual("𝛼".utf8))
            #expect(span.end - span.start == 4)
            let token = try #require(xml.nodes(forXPath: "//*[@data-node='\(atom.id.rawValue)']").first as? XMLElement)
            #expect(token.stringValue == "𝛼" && token.sm02Attribute(forName: "mathvariant")?.stringValue == "normal")
        } else if index == 2 {
            // The released authoring dispatcher consumes \, as thinMu before
            // generic operator glue. Assert that exact public source owner.
            let spaces = document.draft.nodes.filter { $0.spaceIntent != nil }
            #expect(spaces.count == 1)
            let spacing = try #require(spaces.first)
            #expect(spacing.spaceIntent == .thinMu && spacing.glueIntent == nil)
            #expect(document.draft.nodes.allSatisfy { $0.glueIntent == nil })
            guard case .row(let children) = spacing.kind else {
                throw ContractError.invalid("Authored thin space lost its empty row owner")
            }
            #expect(children.isEmpty && spacing.origin.recipeID == AuthoringContract.spaceRecipeID)
            #expect(spacing.origin.spans == [.init(source: document.draft.sources.primary.key, start: 1, end: 3)])
            let span = try #require(spacing.origin.spans.first)
            #expect(try document.draft.sources.primary.slice(span).utf8.elementsEqual(#"\,"#.utf8))
            let token = try #require(xml.nodes(forXPath: "//*[@data-node='\(spacing.id.rawValue)']").first as? XMLElement)
            #expect(token.name == "mspace" && token.sm02Attribute(forName: "data-tex-mu")?.stringValue == "3")
            #expect(token.sm02Attribute(forName: "width")?.stringValue == "0.166666666667em")
            #expect(token.sm02Attribute(forName: "data-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(spacing.origin), as: UTF8.self))
        } else {
            let leaves = try M12Contract.notationPreorder(document).filter { $0.operatorNameAtom != nil }
            #expect(leaves.compactMap(\.operatorNameAtom?.normalizedText).joined() == "a-b*")
            for node in leaves {
                #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").first?.stringValue == node.operatorNameAtom?.normalizedText)
            }
        }
    }
    try run.finish()
}

@Test func m13W24CoreRejectsManualProducerAndCrossRegistryWithoutChangingV3Policy() throws {
    var run = try M13Contract.Run("producer-guards")
    let document = try run.compile("x", stem: "current-x")
    // A controlled validated DTO is a producer-negative, never source acceptance.
    let draft = document.draft
    let manual = try ValidatedNotationDocument(.init(sources: draft.sources, registry: draft.registry, mode: draft.mode,
        producer: .manualContractFixture(id: "M13.manual-negative"), root: draft.root, nodes: draft.nodes,
        atomContractRevision: draft.atomContractRevision), budgets: document.budgets)
    guard case .unsupported(let diagnostics) = try run.export(manual, stem: "manual-producer") else {
        throw ContractError.invalid("W24 Core accepted a manual producer")
    }
    #expect(diagnostics.contains { $0.code == .resourceMismatch })
    let old = CoreExporter(registry: try .w23CommonSource(), middleSpacing: .classlessMiddle)
    #expect(old.producerRevision(for: .presentationW23) == CoreExporter.presentationRevision)
    #expect(CoreExporter.presentationRevision == "W23.M12.presentation.v3")
    let oldCSS = try String(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/Proposal07/presentation.css"), encoding: .utf8)
    #expect(CoreFeatureCarriers.presentationCSS == oldCSS)
    guard case .unsupported = try run.export(document, using: old, stem: "cross-registry") else {
        throw ContractError.invalid("Main9 emitter accepted a W24 registry")
    }
    try run.finish()
}

// W25 structural checks reuse the released logical model/target. These are new
// source calls only when E executes them; native support is not inferred here.
private enum M25Contract {
    static let cssSHA256 = "196e348a652ffe96dd746b0ac8c4e1eda38f58567358893679412d0791cc3d5d"
    static func run(_ family: String) throws -> M13Contract.Run {
        let root = ProcessInfo.processInfo.environment["RHOE_M25_EVIDENCE_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? M12Contract.root.appendingPathComponent("Research/MathML/M12/W25/Runtime")
        return try M13Contract.Run(family, evidenceRoot: root, sourcePrefix: "M25.", countTag: "M25_METHOD_COUNTS",
                                  presentationPolicy: .structuralW25)
    }
    static func element(_ id: NodeID, in xml: XMLDocument) throws -> XMLElement {
        let matches = try xml.nodes(forXPath: "//*[@data-node='\(id.rawValue)']")
        #expect(matches.count == 1)
        return try #require(matches.first as? XMLElement)
    }
    static func children(_ element: XMLElement) -> [XMLElement] {
        (element.children ?? []).compactMap { $0 as? XMLElement }
    }
    static func check(_ bundle: CoreExportBundle, document: ValidatedNotationDocument) throws -> XMLDocument {
        #expect(bundle.notation == document && bundle.resourceDependencies.isEmpty)
        #expect(bundle.stylesheetRevision == CoreExporter.presentationW25Revision)
        #expect(M12Contract.sha(Data(bundle.css.utf8)) == cssSHA256)
        #expect(bundle.css.replacingOccurrences(of: CoreExporter.presentationW25Revision,
            with: CoreExporter.presentationW24Revision) == CoreFeatureCarriers.presentationW24CSS)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == document.draft.sources.primary.text)
        #expect(try xml.nodes(forXPath: "//*[local-name()='svg' or local-name()='img' or local-name()='script' or local-name()='iframe']").isEmpty)
        let publicNodes = try M12Contract.notationPreorder(document)
        let emitted = try xml.nodes(forXPath: "//*[@data-node]").compactMap { $0 as? XMLElement }
        #expect(emitted.compactMap { $0.sm02Attribute(forName: "data-node")?.stringValue } == publicNodes.map { String($0.id.rawValue) })
        var parents: [NodeID: NodeID] = [:]
        for node in publicNodes { for child in node.kind.children { parents[child] = node.id } }
        for node in publicNodes {
            let owner = try element(node.id, in: xml)
            #expect(owner.sm02Attribute(forName: "data-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self))
            var ancestor = owner.parent as? XMLElement, actualParent: String?
            while let next = ancestor {
                if let id = next.sm02Attribute(forName: "data-node")?.stringValue { actualParent = id; break }
                ancestor = next.parent as? XMLElement
            }
            #expect(actualParent == parents[node.id].map { String($0.rawValue) })
        }
        for token in try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo' or local-name()='mtext']") {
            #expect(!(token.stringValue ?? "").unicodeScalars.contains {
                (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value) || (0x100000...0x10fffd).contains($0.value)
            })
        }
        return xml
    }
}

@Test func m25D1FixedMiddleNullAndNestedDelimitersKeepLogicalOwners() throws {
    var run = try M25Contract.run("D1-delimiters")
    let sources = [#"\Bigl(\frac{a}{b}\Bigr)"#, #"\left\{x\middle|x>0\right\}"#,
        #"\left.\frac{\binom{n}{k}}{1+x}\middle|y\right)"#, #"\left(x{\middle|}y\right)"#,
        #"\big.\big(\Bigm|\biggl[\Biggr]"#]
    for (index, source) in sources.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "D1-\(index)-\(mode.rawValue)"
            let document = try run.compile(source, mode: mode, stem: stem)
            let bundle = try M12Contract.exported(run.export(document, stem: stem))
            let xml = try M25Contract.check(bundle, document: document)
            let delimiters = document.draft.nodes.filter { $0.delimiterIntent != nil }
            #expect(!delimiters.isEmpty)
            for node in delimiters {
                let intent = try #require(node.delimiterIntent), definition = try #require(intent.definition)
                let token = try M25Contract.element(node.id, in: xml)
                #expect(token.sm02Attribute(forName: "data-delimiter-id")?.stringValue == definition.id)
                #expect(token.sm02Attribute(forName: "data-delimiter-side")?.stringValue == intent.side.rawValue)
                if definition.logicalText.isEmpty {
                    #expect(token.name == "mspace" && token.sm02Attribute(forName: "width")?.stringValue == (intent.nullPolicy == .zero ? "0em" : "0.12em"))
                    #expect(token.sm02Attribute(forName: "data-null-policy")?.stringValue == intent.nullPolicy.rawValue)
                } else {
                    #expect(token.name == "mo" && token.stringValue == definition.logicalText)
                    #expect(token.sm02Attribute(forName: "lspace")?.stringValue == "0em" && token.sm02Attribute(forName: "rspace")?.stringValue == "0em")
                    switch intent.size {
                    case .fixed(let command, let size):
                        // Pinned delimsizing.ts uses delimiter.ts's four sizes.
                        let recipe = try #require(run.registry.fixedDelimiterCommand(for: command))
                        #expect(recipe.size == size && recipe.atomClass == intent.atomClass)
                        let sizeText = try #require([1: "1.2em", 2: "1.8em", 3: "2.4em", 4: "3em"][size])
                        #expect(token.sm02Attribute(forName: "minsize")?.stringValue == sizeText)
                        #expect(token.sm02Attribute(forName: "maxsize")?.stringValue == sizeText)
                        #expect(token.sm02Attribute(forName: "fence")?.stringValue == ([AtomClass.open, .close].contains(intent.atomClass) ? "true" : "false"))
                    case .automatic(let fence, let participates):
                        #expect(document.draft.nodes.first { $0.id == fence }?.fenceIntent != nil)
                        #expect(!(try token.nodes(forXPath: "ancestor::*[@data-node='\(fence.rawValue)']")).isEmpty)
                        if intent.side == .middle && !participates {
                            #expect(token.sm02Attribute(forName: "minsize")?.stringValue == "1.2em")
                        } else {
                            #expect(token.sm02Attribute(forName: "minsize") == nil && token.sm02Attribute(forName: "maxsize") == nil)
                        }
                    }
                }
            }
        }
    }
    try run.finish()
}

@Test func m25F1BarlessGeneralizedFractionsRetainChildrenFencesAndStyleOverrides() throws {
    var run = try M25Contract.run("F1-fractions")
    let sources = [#"\binom{n}{k}"#, #"\dbinom{n}{k}"#, #"\tbinom{n}{k}"#,
        #"\genfrac{[}{]}{0pt}{2}{a}{b}"#, #"\genfrac{.}{)}{0.4pt}{0}{1}{\frac{a}{b}}"#,
        #"\frac{\binom{n}{k}}{1+\binom{r}{s}}"#]
    for (index, source) in sources.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "F1-\(index)-\(mode.rawValue)"
            let document = try run.compile(source, mode: mode, stem: stem)
            let bundle = try M12Contract.exported(run.export(document, stem: stem))
            let xml = try M25Contract.check(bundle, document: document)
            #expect(document.draft.nodes.contains { $0.generalizedFractionIntent != nil })
            for node in document.draft.nodes {
                guard case .fraction(let numerator, let denominator, _, let bar) = node.kind else { continue }
                let owner = try M25Contract.element(node.id, in: xml)
                let fraction: XMLElement
                if owner.name == "mfrac" { fraction = owner }
                else { fraction = try #require(owner.nodes(forXPath: "./*[local-name()='mfrac'] | ./*[local-name()='mstyle']/*[local-name()='mfrac']").first as? XMLElement) }
                let parts = M25Contract.children(fraction)
                #expect(parts.count == 2)
                #expect(parts.first?.sm02Attribute(forName: "data-node")?.stringValue == String(numerator.rawValue))
                #expect(parts.last?.sm02Attribute(forName: "data-node")?.stringValue == String(denominator.rawValue))
                if !bar { #expect(fraction.sm02Attribute(forName: "linethickness")?.stringValue == "0") }
                if let intent = node.generalizedFractionIntent {
                    #expect(intent.thickness.hasBar == bar)
                    #expect(owner.sm02Attribute(forName: "data-fraction-command")?.stringValue == intent.command.command)
                    #expect(owner.sm02Attribute(forName: "data-fraction-style")?.stringValue == intent.style.rawValue)
                    let expected = [intent.leftDelimiterID, intent.rightDelimiterID].compactMap { $0 }.compactMap {
                        OperatorDelimiterContract.delimiterDefinition(id: $0)?.logicalText
                    }
                    let fences = try owner.nodes(forXPath: "./*[local-name()='mo'][@fence='true'] | ./*[local-name()='mstyle']/*[local-name()='mo'][@fence='true']")
                    #expect(fences.compactMap(\.stringValue) == expected)
                    if intent.style != .inherited {
                        let level = intent.style == .script ? "1" : intent.style == .scriptScript ? "2" : "0"
                        #expect(fraction.sm02Attribute(forName: "scriptlevel")?.stringValue == level)
                        #expect(fraction.sm02Attribute(forName: "displaystyle")?.stringValue == (intent.style == .display ? "true" : "false"))
                    }
                }
            }
        }
    }
    try run.finish()
}

@Test func m25A1AccentsRulesAndCappedSegmentsPreserveNucleiAndAuthoredStyles() throws {
    var run = try M25Contract.run("A1-decorations")
    let sources = [#"\hat{x}"#, #"\widehat{ABC}"#, #"\overlinesegment{AB}"#, #"\underlinesegment{AB}"#,
        #"\overline{\frac{a}{b}}"#, #"\underline{\hat{x}}"#,
        #"\hat{\widehat{ABC}}+\frac{\overlinesegment{x}}{\underlinesegment{y}}"#,
        #"\overlinesegment{{\scriptstyle\widehat{xy}}}+\underlinesegment{{\displaystyle\hat{z}}}"#]
    for (index, source) in sources.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "A1-\(index)-\(mode.rawValue)"
            let document = try run.compile(source, mode: mode, stem: stem)
            let bundle = try M12Contract.exported(run.export(document, stem: stem))
            let xml = try M25Contract.check(bundle, document: document)
            let decorated = document.draft.nodes.filter { $0.decorationIntent != nil }
            #expect(!decorated.isEmpty)
            for node in decorated {
                let intent = try #require(node.decorationIntent)
                guard case .group(let body) = node.kind else { throw ContractError.invalid("Decoration lost its logical nucleus owner") }
                let owner = try M25Contract.element(node.id, in: xml)
                if [.overlinesegment, .underlinesegment].contains(intent.kind) {
                    #expect(owner.name == "mrow" && owner.sm02Attribute(forName: "data-decoration-kind")?.stringValue == intent.kind.rawValue)
                    let wrappers = M25Contract.children(owner)
                    #expect(wrappers.compactMap { $0.sm02Attribute(forName: "class")?.stringValue } == ["rhoe-w23-segment-nucleus", "rhoe-w23-segment-caps", "rhoe-w23-segment-shaft"])
                    let nucleus = try #require(wrappers.first)
                    #expect(M25Contract.children(nucleus).first?.sm02Attribute(forName: "data-node")?.stringValue == String(body.rawValue))
                    #expect(wrappers.dropFirst().allSatisfy { $0.sm02Attribute(forName: "data-node") == nil && $0.sm02Attribute(forName: "data-rhoe-authored-style") == nil })
                } else {
                    let above = intent.kind.placement == .above
                    #expect(owner.name == (above ? "mover" : "munder"))
                    #expect(owner.sm02Attribute(forName: above ? "accent" : "accentunder")?.stringValue == "true")
                    let parts = M25Contract.children(owner)
                    #expect(parts.count == 2 && parts.first?.sm02Attribute(forName: "data-node")?.stringValue == String(body.rawValue))
                    let carrier = try #require(parts.last)
                    let expected = intent.kind == .hat || intent.kind == .widehat ? "^" : "\u{203e}"
                    #expect(carrier.name == "mo" && carrier.stringValue == expected)
                    #expect(carrier.sm02Attribute(forName: "stretchy")?.stringValue == (intent.kind == .hat ? "false" : "true"))
                }
            }
            for node in document.draft.nodes where node.mathStyle != nil {
                let owner = try M25Contract.element(node.id, in: xml)
                #expect(owner.sm02Attribute(forName: "data-rhoe-authored-style")?.stringValue == node.mathStyle?.rawValue)
            }
        }
    }
    try run.finish()
}

@Test func m25T1TablesKeepCellsAlignmentStyleAndAuthoredDisplayGapWithRecovery() throws {
    var run = try M25Contract.run("T1-tables")
    let matrixSources = [#"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
        #"\begin{array}{rl}a&b\\c&d\end{array}"#,
        #"\begin{pmatrix}\binom{n}{k}&\hat{x}\\{\scriptstyle a}&\underlinesegment{b}\end{pmatrix}"#]
    var cases: [(String, MathMode)] = matrixSources.flatMap { source in [(source, MathMode.inline), (source, MathMode.display)] }
    let displaySource = #"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#
    cases.append((displaySource, .display))
    for (index, pair) in cases.enumerated() {
        let stem = "T1-\(index)-\(pair.1.rawValue)"
        let document = try run.compile(pair.0, mode: pair.1, stem: stem)
        let bundle = try M12Contract.exported(run.export(document, stem: stem))
        let xml = try M25Contract.check(bundle, document: document)
        var tables = 0
        for node in document.draft.nodes {
            guard case .table(let rows, let intent) = node.kind else { continue }
            tables += 1
            let owner = try M25Contract.element(node.id, in: xml)
            #expect(owner.name == "mtable")
            let emittedRows = M25Contract.children(owner)
            #expect(emittedRows.count == rows.count)
            for (rowIndex, row) in rows.enumerated() {
                let cells = M25Contract.children(emittedRows[rowIndex])
                #expect(cells.count == row.count)
                for (column, cell) in row.enumerated() {
                    #expect(cells[column].sm02Attribute(forName: "style")?.stringValue == "text-align:" + intent.columnAlignments[column].rawValue)
                    #expect(!(try cells[column].nodes(forXPath: ".//*[@data-node='\(cell.rawValue)']")).isEmpty)
                    let style = try #require(cells[column].nodes(forXPath: ".//*[local-name()='mstyle']").first as? XMLElement)
                    let level = intent.cellStyle == .script ? "1" : intent.cellStyle == .scriptScript ? "2" : "0"
                    #expect(style.sm02Attribute(forName: "scriptlevel")?.stringValue == level)
                    #expect(style.sm02Attribute(forName: "displaystyle")?.stringValue == (intent.cellStyle == .display ? "true" : "false"))
                }
            }
            if intent.environment.isDisplayEnvironment {
                #expect(intent.displayProvenance != nil && intent.ignoredDisplayBreaks.isEmpty)
                #expect(owner.sm02Attribute(forName: "data-display-environment")?.stringValue == intent.environment.rawValue)
                let distance = try #require(intent.authoring?.rowDistances.first)
                #expect(distance.length.value == 1 && distance.length.unit == .pt)
                #expect(emittedRows[distance.row].sm02Attribute(forName: "data-row-distance-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(distance.origin), as: UTF8.self))
                #expect(!(try owner.nodes(forXPath: ".//*[local-name()='mpadded']")).isEmpty)
            }
        }
        #expect(tables > 0)
    }
    // Exact display-only negative, then normal recovery on the same compiler.
    let rejectedRequest = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "M25.T1-inline-negative", revision: 1),
        text: displaySource, profile: W24Contract.sourceProfile)), registry: run.registry.identity, mode: .inline)
    try InspectionEncoding.encode(rejectedRequest).write(to: run.directory.appendingPathComponent("T1-inline-negative.REQUEST.json"), options: .withoutOverwriting)
    run.sourceCalls += 1
    let rejected = try run.compiler.compile(rejectedRequest)
    try InspectionEncoding.encode(rejected).write(to: run.directory.appendingPathComponent("T1-inline-negative.SOURCE.json"), options: .withoutOverwriting)
    guard case .rejected(let diagnostics) = rejected else { throw ContractError.invalid("Display-only align* accepted inline") }
    #expect(diagnostics.contains { $0.code == .invalidSyntax && $0.severity == .error })
    let recovery = try run.compile("x+1", stem: "T1-recovery")
    _ = try M25Contract.check(M12Contract.exported(run.export(recovery, stem: "T1-recovery")), document: recovery)
    try run.finish()
}

@Test func m25PresentationPolicyIsExplicitAndReleasedV3KeepsItsWholeOutcome() throws {
    var run = try M25Contract.run("policy-conservation")
    let document = try run.compile(#"\big(\Bigm|"#, stem: "policy-fixed")
    let current = try M12Contract.exported(run.export(document, stem: "policy-current"))
    _ = try M25Contract.check(current, document: document)
    let defaultExporter = CoreExporter(registry: run.registry, middleSpacing: .classlessMiddle)
    let releasedExporter = CoreExporter(registry: run.registry, middleSpacing: .classlessMiddle, presentationPolicy: .released)
    let oldOutcome = try run.export(document, using: defaultExporter, stem: "policy-default")
    let explicitOutcome = try run.export(document, using: releasedExporter, stem: "policy-released")
    #expect(try InspectionEncoding.encode(oldOutcome) == InspectionEncoding.encode(explicitOutcome))
    let old = try M12Contract.exported(oldOutcome)
    #expect(defaultExporter.presentationPolicy == .released && old.stylesheetRevision == "W24.M13.presentation.v3")
    #expect(M12Contract.sha(Data(old.css.utf8)) == M13Contract.cssSHA256)
    #expect(current.markup.replacingOccurrences(of: CoreExporter.presentationW25Revision, with: CoreExporter.presentationW24Revision)
        .replacingOccurrences(of: " fence=\"false\"", with: " fence=\"true\"") == old.markup)
    let oldXML = try XMLDocument(xmlString: old.markup), newXML = try XMLDocument(xmlString: current.markup)
    for node in document.draft.nodes where node.delimiterIntent != nil {
        #expect(try M25Contract.element(node.id, in: oldXML).sm02Attribute(forName: "fence")?.stringValue == "true")
        #expect(try M25Contract.element(node.id, in: newXML).sm02Attribute(forName: "fence")?.stringValue == "false")
    }
    for (index, target) in [CoreTarget.candidate2025, .convergenceW19].enumerated() {
        #expect(run.exporter.producerRevision(for: target) == nil)
        guard case .unsupported = try run.export(document, target: target, stem: "policy-reject-\(index)") else {
            throw ContractError.invalid("W25 policy leaked to a historical Core target")
        }
    }
    let wrongRegistry = CoreExporter(registry: try .w23CommonSource(), middleSpacing: .classlessMiddle, presentationPolicy: .structuralW25)
    let wrongMiddle = CoreExporter(registry: run.registry, presentationPolicy: .structuralW25)
    #expect(wrongRegistry.producerRevision(for: .presentationW23) == nil && wrongMiddle.producerRevision(for: .presentationW23) == nil)
    try run.finish()
}

// W26 tests are authored source controls. Execution requires a fresh E grant;
// the retained W25 results never count as calls of these new methods.
private enum M26Contract {
    static let cssSHA256 = "20109080e2ff3684eae37ffde93567dc0d0210e40673ace84b75ec70751d2ca3"
    static func run(_ family: String) throws -> M13Contract.Run {
        let root = ProcessInfo.processInfo.environment["RHOE_M26_EVIDENCE_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? M12Contract.root.appendingPathComponent("Research/MathML/M12/W26/Runtime")
        return try M13Contract.Run(family, evidenceRoot: root, sourcePrefix: "M26.", countTag: "M26_METHOD_COUNTS",
                                  presentationPolicy: .structuralW26)
    }
    static func check(_ bundle: CoreExportBundle, document: ValidatedNotationDocument) throws -> XMLDocument {
        #expect(bundle.notation == document && bundle.resourceDependencies.isEmpty)
        #expect(bundle.stylesheetRevision == CoreExporter.presentationW26Revision)
        #expect(M12Contract.sha(Data(bundle.css.utf8)) == cssSHA256)
        let fixture = try Data(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/W26/Structural01/presentation.css"))
        #expect(Data(bundle.css.utf8) == fixture)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == document.draft.sources.primary.text)
        #expect(try xml.nodes(forXPath: "//*[local-name()='svg' or local-name()='img' or local-name()='script' or local-name()='iframe' or local-name()='menclose']").isEmpty)
        let nodes = try M12Contract.notationPreorder(document)
        let emitted = try xml.nodes(forXPath: "//*[@data-node]").compactMap { $0 as? XMLElement }
        #expect(emitted.compactMap { $0.sm02Attribute(forName: "data-node")?.stringValue } == nodes.map { String($0.id.rawValue) })
        var parents: [NodeID: NodeID] = [:]
        for node in nodes { for child in node.kind.children { parents[child] = node.id } }
        for node in nodes {
            let owner = try M25Contract.element(node.id, in: xml)
            #expect(owner.sm02Attribute(forName: "data-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self))
            var ancestor = owner.parent as? XMLElement, actualParent: String?
            while let next = ancestor {
                if let id = next.sm02Attribute(forName: "data-node")?.stringValue { actualParent = id; break }
                ancestor = next.parent as? XMLElement
            }
            #expect(actualParent == parents[node.id].map { String($0.rawValue) })
            if let style = node.mathStyle {
                #expect(owner.sm02Attribute(forName: "data-rhoe-authored-style")?.stringValue == style.rawValue)
            }
        }
        for token in try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo' or local-name()='mtext']") {
            #expect(!(token.stringValue ?? "").unicodeScalars.contains {
                (0xe000...0xf8ff).contains($0.value) || (0xf0000...0xffffd).contains($0.value) || (0x100000...0x10fffd).contains($0.value)
            })
        }
        return xml
    }

    static func checkTables(_ xml: XMLDocument, document: ValidatedNotationDocument) throws {
        var count = 0
        for node in document.draft.nodes {
            guard case .table(let rows, let intent) = node.kind else { continue }
            count += 1
            let owner = try M25Contract.element(node.id, in: xml)
            #expect(owner.name == "mtable")
            if let authoring = intent.authoring, !authoring.isEmpty {
                let payload = try #require(owner.sm02Attribute(forName: "data-rhoe-table-authoring")?.stringValue)
                #expect(try JSONDecoder().decode(TableAuthoringIntent.self, from: Data(payload.utf8)) == authoring)
                #expect(payload == String(decoding: try InspectionEncoding.encode(authoring), as: UTF8.self))
            }
            let emittedRows = M25Contract.children(owner)
            #expect(emittedRows.count == rows.count)
            for (r, row) in rows.enumerated() {
                let cells = M25Contract.children(emittedRows[r])
                #expect(cells.count == row.count)
                for (c, cell) in row.enumerated() {
                    #expect(cells[c].sm02Attribute(forName: "style")?.stringValue == "text-align:" + intent.columnAlignments[c].rawValue)
                    #expect(try cells[c].nodes(forXPath: ".//*[@data-node='\(cell.rawValue)']").count == 1)
                    let style = try #require(cells[c].nodes(forXPath: ".//*[local-name()='mstyle']").first as? XMLElement)
                    #expect(style.sm02Attribute(forName: "scriptlevel")?.stringValue == (intent.cellStyle == .script ? "1" : "0"))
                    #expect(style.sm02Attribute(forName: "displaystyle")?.stringValue == (intent.cellStyle == .display ? "true" : "false"))
                }
            }
        }
        #expect(count > 0)
    }
}

@Test func m26T1SingleRulesKeepIndependentSidesBoundariesAndFullAuthoring() throws {
    var run = try M26Contract.run("T1-single-rules")
    let sources = [#"\begin{array}{|l:r|}\hline a&b\\\hdashline c&d\\\hline\end{array}"#,
        #"\begin{darray}{:r|l:}\hdashline a&b\\c&d\\\hline\end{darray}"#,
        #"\begin{pmatrix}a&b\\\hline c&d\end{pmatrix}"#]
    for (index, source) in sources.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "single-\(index)-\(mode.rawValue)"
            let document = try run.compile(source, mode: mode, stem: stem)
            let xml = try M26Contract.check(M12Contract.exported(run.export(document, stem: stem)), document: document)
            try M26Contract.checkTables(xml, document: document)
            let cells = try xml.nodes(forXPath: "//*[local-name()='mtable'][@data-node]/*[local-name()='mtr']/*[local-name()='mtd']").compactMap { $0 as? XMLElement }
            #expect(cells.count == 4)
            func side(_ index: Int, _ side: String) -> String? { cells[index].sm02Attribute(forName: "data-rhoe-rule-" + side)?.stringValue }
            if index == 0 {
                #expect(side(0, "top") == "solid" && side(1, "top") == "solid")
                #expect(side(2, "top") == "dashed" && side(3, "top") == "dashed")
                #expect(side(2, "bottom") == "solid" && side(3, "bottom") == "solid")
                #expect(side(0, "left") == "solid" && side(2, "left") == "solid")
                #expect(side(1, "left") == "dashed" && side(3, "left") == "dashed")
                #expect(side(1, "right") == "solid" && side(3, "right") == "solid")
                #expect(side(0, "right") == nil && side(1, "bottom") == nil)
            } else if index == 1 {
                #expect(side(0, "top") == "dashed" && side(2, "top") == nil)
                #expect(side(0, "left") == "dashed" && side(1, "left") == "solid" && side(1, "right") == "dashed")
                #expect(side(2, "bottom") == "solid")
            } else {
                #expect(side(0, "top") == nil && side(2, "top") == "solid")
                #expect(cells.allSatisfy { $0.sm02Attribute(forName: "data-rhoe-rule-left") == nil && $0.sm02Attribute(forName: "data-rhoe-rule-right") == nil })
            }
            for node in document.draft.nodes {
                guard case .table(_, let intent) = node.kind, let a = intent.authoring else { continue }
                for rule in a.horizontalRules {
                    #expect(try rule.origin.spans.map { try document.draft.sources.primary.slice($0) } == [rule.style == .solid ? #"\hline"# : #"\hdashline"#])
                }
                for rule in a.verticalRules {
                    #expect(try rule.origin.spans.map { try document.draft.sources.primary.slice($0) } == [rule.style == .solid ? "|" : ":"])
                }
            }
        }
    }
    try run.finish()
}

@Test func m26T1DisplayRulesComposeWithSignedGapsAndAuthoredCellStyles() throws {
    var run = try M26Contract.run("T1-rule-gap-style")
    let sources = [#"\begin{align*}\hline {\scriptstyle\hat{x}}&=b\\[1pt]\hdashline c&=d\end{align*}"#,
        #"\begin{gather*}a\\[-1pt]\hline b\end{gather*}"#,
        #"\begin{alignat*}{1}a&=b\\[0.2em]\hdashline c&=d\end{alignat*}"#,
        #"\begin{split}a&=b\\[0.1ex]\hline c&={\displaystyle\underlinesegment{d}}\end{split}"#]
    for (index, source) in sources.enumerated() {
        let stem = "gap-\(index)"
        let document = try run.compile(source, stem: stem)
        let xml = try M26Contract.check(M12Contract.exported(run.export(document, stem: stem)), document: document)
        try M26Contract.checkTables(xml, document: document)
        let table = try #require(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
        let owner = try M25Contract.element(table.id, in: xml)
        #expect(owner.sm02Attribute(forName: "class")?.stringValue == "rhoe-w23-gap-table rhoe-w26-rule-table")
        let rows = M25Contract.children(owner)
        #expect(rows.count == 2)
        let firstCell = try #require(M25Contract.children(rows[0]).first)
        let padding = try #require(M25Contract.children(firstCell).first)
        #expect(padding.name == "mpadded")
        let strut = try #require(padding.nodes(forXPath: ".//*[local-name()='mspace'][@height='0.84em']").first as? XMLElement)
        let expectedDepths = ["0.46em", "0.36em", "0.56em", "0.4031em"]
        #expect(strut.sm02Attribute(forName: "depth")?.stringValue == expectedDepths[index])
        #expect(padding.sm02Attribute(forName: "depth")?.stringValue == (index == 1 ? "+0.2em" : "+0.3em"))
        guard case .table(_, let intent) = table.kind else { throw ContractError.invalid("Missing actual table") }
        let distance = try #require(intent.authoring?.rowDistances.first)
        #expect(distance.row == 0)
        #expect(rows[0].sm02Attribute(forName: "data-row-distance-origin")?.stringValue == String(decoding: try InspectionEncoding.encode(distance.origin), as: UTF8.self))
    }
    try run.finish()
}

@Test func m26T1RepeatedRulesArrayDistancesAndNegativeTrailingFramesStayExplicitWithRecovery() throws {
    var run = try M26Contract.run("T1-negative-recovery")
    let cases = [(#"\begin{array}{c}\hline\hdashline a\\b\end{array}"#, "one rule per boundary"),
        (#"\begin{array}{|:c}a\\b\end{array}"#, "one rule per boundary"),
        (#"\begin{array}{c}a\\\hline\hline\hline b\end{array}"#, "one rule per boundary"),
        (#"\begin{align*}\hline a&=b\\[-1pt]\end{align*}"#, "negative trailing row distance")]
    for (index, pair) in cases.enumerated() {
        let stem = "unsupported-\(index)"
        let document = try run.compile(pair.0, stem: stem)
        let before = try InspectionEncoding.encode(document)
        guard case .unsupported(let diagnostics) = try run.export(document, stem: stem) else {
            throw ContractError.invalid("W26 silently collapsed an unsupported table authoring case")
        }
        let diagnostic = try #require(diagnostics.first { $0.code == .unsupportedFeature && $0.severity == .error })
        #expect(diagnostic.message.contains(pair.1))
        let table = try #require(document.draft.nodes.first { if case .table = $0.kind { return true }; return false })
        guard case .table(_, let intent) = table.kind, let a = intent.authoring else { throw ContractError.invalid("Missing actual authoring record") }
        let origins = a.rowDistances.map(\.origin) + a.horizontalRules.map(\.origin) + a.verticalRules.map(\.origin)
        #expect(diagnostic.spans == origins.flatMap(\.spans))
        #expect(try InspectionEncoding.encode(document) == before)
    }
    // Row distances outside the display environments and two solid rules on
    // one boundary were refused here until WP1; they now export.
    for (index, source) in [#"\begin{array}{c}a\\[1pt]b\end{array}"#, #"\begin{array}{c||c}a&b\end{array}"#].enumerated() {
        let document = try run.compile(source, stem: "supported-\(index)")
        let bundle = try M12Contract.exported(run.export(document, stem: "supported-\(index)"))
        // Only these documents carry the added rules; the pinned W26 bytes stay their prefix.
        let pinned = try Data(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/W26/Structural01/presentation.css"))
        #expect(Data(bundle.css.utf8).starts(with: pinned) && bundle.css.utf8.count > pinned.count)
        #expect(bundle.stylesheetRevision == CoreExporter.presentationW26Revision)
        _ = try XMLDocument(xmlString: bundle.markup)
    }
    let recovery = try run.compile(#"\begin{array}{c|c}x&1\end{array}"#, stem: "recovery")
    let xml = try M26Contract.check(M12Contract.exported(run.export(recovery, stem: "recovery")), document: recovery)
    try M26Contract.checkTables(xml, document: recovery)
    try run.finish()
}

@Test func m26A1SelectedArrowsBracesHarpoonsAndBracketsKeepNucleiAndMixedStyles() throws {
    var run = try M26Contract.run("A1-selected-decorations")
    let sources = [#"\vec{x}+\dot{x}+\ddot{x}"#, #"\overbrace{AB}+\underbrace{CD}"#,
        #"\overrightarrow{AB}+\underleftarrow{CD}"#, #"\overleftharpoon{AB}+\overrightharpoon{CD}"#,
        #"\overbracket{AB}+\underbracket{CD}"#,
        #"\overbrace{{\scriptstyle\widecheck{AB}}}+\underlinesegment{{\displaystyle\utilde{xy}}}"#]
    let golden: [DecorationKind: String] = [.vec: "\u{20d7}", .dot: "\u{02d9}", .ddot: "\u{00a8}",
        .overbrace: "\u{23de}", .underbrace: "\u{23df}", .overrightarrow: "\u{2192}", .underleftarrow: "\u{2190}",
        .overleftharpoon: "\u{21bc}", .overrightharpoon: "\u{21c0}", .overbracket: "\u{23b4}", .underbracket: "\u{23b5}",
        .widecheck: "\u{02c7}", .utilde: "~"]
    for (index, source) in sources.enumerated() {
        for mode in [MathMode.inline, .display] {
            let stem = "selected-\(index)-\(mode.rawValue)"
            let document = try run.compile(source, mode: mode, stem: stem)
            let xml = try M26Contract.check(M12Contract.exported(run.export(document, stem: stem)), document: document)
            let decorated = document.draft.nodes.filter { $0.decorationIntent != nil }
            #expect(decorated.count >= 2)
            for node in decorated {
                let intent = try #require(node.decorationIntent)
                guard case .group(let body) = node.kind else { throw ContractError.invalid("Decoration lost its nucleus owner") }
                let owner = try M25Contract.element(node.id, in: xml)
                if intent.kind == .underlinesegment {
                    #expect(owner.name == "mrow" && owner.sm02Attribute(forName: "data-placement")?.stringValue == "below")
                    #expect(try owner.nodes(forXPath: "./*[contains(@class,'segment-nucleus')]/*[@data-node='\(body.rawValue)']").count == 1)
                } else {
                    let above = intent.kind.placement == .above
                    #expect(owner.name == (above ? "mover" : "munder"))
                    #expect(owner.sm02Attribute(forName: above ? "accent" : "accentunder")?.stringValue == "true")
                    let parts = M25Contract.children(owner)
                    #expect(parts.count == 2 && parts.first?.sm02Attribute(forName: "data-node")?.stringValue == String(body.rawValue))
                    let carrier = try #require(parts.last)
                    #expect(carrier.name == "mo" && carrier.stringValue == golden[intent.kind])
                    #expect(carrier.sm02Attribute(forName: "stretchy")?.stringValue == ([DecorationKind.vec, .dot, .ddot].contains(intent.kind) ? "false" : "true"))
                }
            }
        }
    }
    try run.finish()
}

@Test func m26PolicyKeepsReleasedAndW25OutcomesAndRefusesHistoricalTargets() throws {
    var run = try M26Contract.run("policy-conservation")
    let w25 = CoreExporter(registry: run.registry, middleSpacing: .classlessMiddle, presentationPolicy: .structuralW25)
    let released = CoreExporter(registry: run.registry, middleSpacing: .classlessMiddle, presentationPolicy: .released)
    let defaultExporter = CoreExporter(registry: run.registry, middleSpacing: .classlessMiddle)
    let sources = [#"\big(\Bigm|"#, #"\overbrace{x}+\binom{n}{k}"#,
        #"\begin{align*}a&=b\\[1pt]c&=d\end{align*}"#]
    for (index, source) in sources.enumerated() {
        let stem = "policy-\(index)"
        let document = try run.compile(source, stem: stem)
        let current = try M12Contract.exported(run.export(document, stem: stem + "-current"))
        _ = try M26Contract.check(current, document: document)
        let old = try M12Contract.exported(run.export(document, using: w25, stem: stem + "-w25"))
        _ = try M25Contract.check(old, document: document)
        if index != 2 {
            #expect(current.markup.replacingOccurrences(of: CoreExporter.presentationW26Revision, with: CoreExporter.presentationW25Revision) == old.markup)
        }
        let explicit = try run.export(document, using: released, stem: stem + "-released")
        let implicit = try run.export(document, using: defaultExporter, stem: stem + "-default")
        #expect(try InspectionEncoding.encode(explicit) == InspectionEncoding.encode(implicit))
        if index == 0 {
            for (n, target) in [CoreTarget.candidate2025, .convergenceW19].enumerated() {
                #expect(run.exporter.producerRevision(for: target) == nil)
                guard case .unsupported = try run.export(document, target: target, stem: "historical-\(n)") else {
                    throw ContractError.invalid("W26 policy leaked into a historical Core target")
                }
            }
        }
    }
    let rules = try run.compile(#"\begin{array}{c|c}a&b\end{array}"#, stem: "policy-rules")
    _ = try M26Contract.check(M12Contract.exported(run.export(rules, stem: "policy-rules-current")), document: rules)
    for (label, exporter) in [("w25", w25), ("released", released)] {
        guard case .unsupported = try run.export(rules, using: exporter, stem: "policy-rules-" + label) else {
            throw ContractError.invalid("W26 rule support leaked into a frozen policy")
        }
    }
    let wrongRegistry = CoreExporter(registry: try .w23CommonSource(), middleSpacing: .classlessMiddle, presentationPolicy: .structuralW26)
    let wrongMiddle = CoreExporter(registry: run.registry, presentationPolicy: .structuralW26)
    #expect(wrongRegistry.producerRevision(for: .presentationW23) == nil && wrongMiddle.producerRevision(for: .presentationW23) == nil)
    #expect(M12Contract.sha(Data(CoreFeatureCarriers.presentationW24CSS.utf8)) == M13Contract.cssSHA256)
    #expect(M12Contract.sha(Data(CoreFeatureCarriers.presentationW25CSS.utf8)) == M25Contract.cssSHA256)
    try run.finish()
}

enum M12Contract {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static var originals: URL { root.appendingPathComponent("Research/MathML/M12/Evidence/Local/Original48-read02") }
    struct File: Decodable { let path: String; let bytes: Int; let sha256: String }
    struct Case: Decodable {
        let id: String; let mode: MathMode; let family: String
        let originalRow: File; let request: File; let compilation: File
        let compileOutcome: File; let oldCore: File; let sourceUTF8SHA256: String
    }
    struct Index: Decodable { let rows: [Case] }
    struct Original: Decodable {
        let id: String; let request: CompileRequest
        let compilation: CompilationAvailability; let core: CoreExportOutcome
        var document: ValidatedNotationDocument {
            get throws {
                guard case .completed(.compiled(let document)) = compilation else {
                    throw ContractError.invalid("Original48 must retain a compiled outcome")
                }
                return document
            }
        }
    }
    static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func cases() throws -> [(Case, Original)] {
        let index = try JSONDecoder().decode(Index.self, from: Data(contentsOf: originals.appendingPathComponent("INDEX.json")))
        guard index.rows.count == 48 else { throw ContractError.invalid("Original48 count changed") }
        return try index.rows.map { row in
            for file in [row.originalRow, row.request, row.compilation, row.compileOutcome, row.oldCore] {
                guard !file.path.contains(".."), !file.path.hasPrefix("/") else { throw ContractError.invalid("Unsafe M12 original path") }
                let data = try Data(contentsOf: originals.appendingPathComponent(file.path))
                guard data.count == file.bytes, sha(data) == file.sha256 else { throw ContractError.invalid("M12 original file hash mismatch") }
            }
            let data = try Data(contentsOf: originals.appendingPathComponent(row.originalRow.path))
            let original = try JSONDecoder().decode(Original.self, from: data)
            guard original.id == row.id, original.request.mode == row.mode,
                  sha(Data(original.request.sources.primary.text.utf8)) == row.sourceUTF8SHA256,
                  try original.document.draft.sources == original.request.sources else {
                throw ContractError.invalid("Original48 source/request/document identity differs")
            }
            return (row, original)
        }
    }
    static func exported(_ outcome: CoreExportOutcome) throws -> CoreExportBundle {
        guard case .exported(let bundle) = outcome else {
            throw ContractError.invalid("M12 expected exported: " + String(decoding: try InspectionEncoding.encode(outcome), as: UTF8.self))
        }
        return bundle
    }
    static func compile(_ text: String, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        let registry = try RegistrySnapshot.featuresDisplayDotlessV2()
        let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "M12.control", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode)
        guard case .compiled(let document) = try TeXCompiler(registry: registry).compile(request) else {
            throw ContractError.invalid("M12 declared control did not compile")
        }
        return document
    }
    static func exporter() throws -> CoreExporter {
        CoreExporter(registry: try .featuresDisplayDotlessV2(), middleSpacing: .classlessMiddle)
    }
    static func evidenceDirectory(cohort: String = "original48") throws -> URL {
        guard ["original48", "common48", "segmentShift", "rawSource", "authoredShift"].contains(cohort) else { throw ContractError.invalid("Unknown M12 evidence cohort") }
        let parent = ProcessInfo.processInfo.environment["RHOE_M12_EVIDENCE_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? root.appendingPathComponent("Research/MathML/M12/Evidence/Runtime")
        let directory = parent.appendingPathComponent(cohort + "-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    static func save(_ outcome: CoreExportOutcome, to directory: URL, name: String) throws -> String {
        let data = try InspectionEncoding.encode(outcome)
        try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
        return sha(data)
    }
    static func xmlElementsPreorder(_ document: XMLDocument) -> [XMLElement] {
        var pending = (document.children ?? []).reversed().map { $0 }
        var result: [XMLElement] = []
        while let node = pending.popLast() {
            if let element = node as? XMLElement { result.append(element) }
            pending.append(contentsOf: (node.children ?? []).reversed())
        }
        return result
    }
    static func notationPreorder(_ document: ValidatedNotationDocument) throws -> [NotationNode] {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var pending = [document.draft.root], result: [NotationNode] = []
        while let id = pending.popLast() {
            guard let node = nodes[id] else { throw ContractError.invalid("Validated tree lost an owner") }
            result.append(node)
            pending.append(contentsOf: node.kind.children.reversed())
        }
        return result
    }
}

@Test func m12Original48NewPresentationAndWholeOldOutcomeConservation() throws {
    let registry = try RegistrySnapshot.featuresDisplayDotlessV2(), emitter = try M12Contract.exporter()
    let exactCSS = try String(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/Proposal07/presentation.css"), encoding: .utf8)
    let evidence = try M12Contract.evidenceDirectory()
    var segmentLanes = 0, gapLanes = 0, coreCalls = 0
    var ledger: [[String: Any]] = []
    for (row, original) in try M12Contract.cases() {
        let document = try original.document
        let stem = row.id + "." + row.mode.rawValue
        try JSONSerialization.data(withJSONObject: ["id": row.id, "mode": row.mode.rawValue,
            "originalRowSHA256": row.originalRow.sha256, "sourceUTF8SHA256": row.sourceUTF8SHA256], options: [.sortedKeys])
            .write(to: evidence.appendingPathComponent(stem + ".PREENTRY.json"), options: .withoutOverwriting)
        #expect(original.request.registry == registry.identity && document.draft.registry == registry.identity)
        coreCalls += 1; let legacyBefore = try emitter.export(document, target: .candidate2025)
        let legacySHA = try M12Contract.save(legacyBefore, to: evidence, name: stem + ".Legacy.json")
        coreCalls += 1; let convergenceBefore = try emitter.export(document, target: .convergenceW19)
        let convergenceSHA = try M12Contract.save(convergenceBefore, to: evidence, name: stem + ".Convergence.json")
        #expect(try InspectionEncoding.encode(legacyBefore) == InspectionEncoding.encode(original.core))
        guard case .unsupported = legacyBefore, case .unsupported = convergenceBefore else {
            throw ContractError.invalid("Frozen48 old target must retain actual unsupported outcome")
        }
        coreCalls += 1; let current = try emitter.export(document, target: .presentationW23)
        let currentSHA = try M12Contract.save(current, to: evidence, name: stem + ".Presentation.json")
        let bundle = try M12Contract.exported(current)
        #expect(bundle.notation == document && bundle.coreSnapshot == .presentationW23)
        #expect(bundle.coreSnapshot.classification == .presentation)
        #expect(bundle.stylesheetRevision == CoreExporter.presentationRevision && bundle.css == exactCSS)
        #expect(bundle.resourceDependencies.isEmpty)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[namespace-uri()!='http://www.w3.org/1998/Math/MathML']").isEmpty)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue?.utf8.elementsEqual(original.request.sources.primary.text.utf8) == true)
        #expect(try xml.nodes(forXPath: "/*/@data-mathml-target").first?.stringValue == CoreTarget.presentationW23.rawValue)
        #expect(try xml.nodes(forXPath: "/*/@data-mathml-classification").first?.stringValue == "PresentationMathML")
        for node in document.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        let lineCount = document.draft.nodes.filter { $0.decorationIntent.map { [.overlinesegment, .underlinesegment].contains($0.kind) } ?? false }.count
        if row.family == "lineSegment" {
            segmentLanes += 1
            #expect(try xml.nodes(forXPath: "//*[@class='rhoe-w23-segment']").count == lineCount)
            #expect(try xml.nodes(forXPath: "//*[@class='rhoe-w23-segment-caps']").count == lineCount)
            #expect(try xml.nodes(forXPath: "//*[@class='rhoe-w23-segment-shaft']").count == lineCount)
        } else {
            gapLanes += 1
            #expect(try xml.nodes(forXPath: "//*[@class='rhoe-w23-gap-table']").count == 1)
            #expect(try xml.nodes(forXPath: "//*[@data-row-distance-origin]").count == 1)
            #expect(try xml.nodes(forXPath: "//*[local-name()='mpadded']").count >= 2)
        }
        coreCalls += 1; let legacyAfter = try emitter.export(document, target: .candidate2025)
        coreCalls += 1; let convergenceAfter = try emitter.export(document, target: .convergenceW19)
        let sameLegacy = try InspectionEncoding.encode(legacyAfter) == InspectionEncoding.encode(legacyBefore)
        let sameConvergence = try InspectionEncoding.encode(convergenceAfter) == InspectionEncoding.encode(convergenceBefore)
        #expect(sameLegacy && sameConvergence)
        let terminal: [String: Any] = ["id": row.id, "mode": row.mode.rawValue, "emitterDisposition": "exported",
            "frameworkAssertionsAreSeparate": true, "legacySHA256": legacySHA, "convergenceSHA256": convergenceSHA,
            "presentationSHA256": currentSHA, "legacyBeforeAfterEqual": sameLegacy, "convergenceBeforeAfterEqual": sameConvergence,
            "browser": "notRun", "native": "notRun"]
        try JSONSerialization.data(withJSONObject: terminal, options: [.sortedKeys])
            .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
        ledger.append(terminal)
    }
    #expect(segmentLanes == 32 && gapLanes == 16)
    try JSONSerialization.data(withJSONObject: ledger, options: [.sortedKeys]).write(to: evidence.appendingPathComponent("LEDGER.json"), options: .withoutOverwriting)
    let counts: [String: Any] = ["retainedCompiledInputs": ledger.count, "newSourceCalls": 0, "CoreCalls": coreCalls,
        "newPresentationExported": ledger.count, "segmentLanes": segmentLanes, "gapLanes": gapLanes,
        "browserRuns": 0, "nativeRuns": 0, "evidenceDirectory": evidence.path,
        "policyRevision": CoreExporter.presentationRevision, "CSSSHA256": M12Contract.sha(Data(exactCSS.utf8))]
    let countData = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
    try countData.write(to: evidence.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
    print("M12_ORIGINAL48_METHOD_COUNTS=" + String(decoding: countData, as: UTF8.self))
}

@Test func m12PresentationTargetIsExplicitAndDoesNotWidenOldSelections() throws {
    #expect(CoreTarget.candidate2025.classification == .core && CoreTarget.convergenceW19.classification == .core)
    #expect(CoreTarget.presentationW23.rawValue == "urn:rhoe:mathml-presentation:w23:v1")
    let old = CoreExporter(registry: try .featuresStretchDotlessV2(), middleSpacing: .classlessMiddle)
    #expect(old.producerRevision(for: .presentationW23) == nil)
    for text in [#"\overlinesegment{}"#, #"\underlinesegment{\frac{x_i}{y^2}}"#,
                 #"x^{\overlinesegment{a+b}}"#, #"\overlinesegment{\underlinesegment{x}}+y"#,
                 #"\overlinesegment{a<b\&c}"#] {
        for mode in [MathMode.inline, .display] {
            let document = try M12Contract.compile(text, mode: mode)
            let bundle = try M12Contract.exported(M12Contract.exporter().export(document, target: .presentationW23))
            let xml = try XMLDocument(xmlString: bundle.markup)
            #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == text)
            #expect(!bundle.css.contains("url(") && !bundle.css.contains("@import"))
            #expect(try xml.nodes(forXPath: "//*[local-name()='svg' or local-name()='image' or local-name()='img' or local-name()='script']").isEmpty)
        }
    }
}

@Test func m12SegmentShiftPolicyScopesAboveNucleiAndRetainsActualSourceContexts() throws {
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    guard compiler.producerRevision == W23Contract.compilerProducer else {
        throw ContractError.invalid("Segment shift controls require the actual common compiler")
    }
    let emitter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let exactCSS = try String(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/Proposal07/presentation.css"), encoding: .utf8)
    #expect(CoreExporter.presentationRevision == "W23.M12.presentation.v3")
    #expect(exactCSS.components(separatedBy: "math-shift:").count == 3)
    #expect(exactCSS.contains(".rhoe-w23-segment[data-placement=\"above\"] > .rhoe-w23-segment-nucleus { math-shift: compact; }"))
    // Under nuclei have no reset. They inherit normal or an outer cramped
    // state; nested above/under wrappers cannot select a sibling's nucleus.
    let controls: [(String, String, [String])] = [
        ("above", #"\overlinesegment{x^2}"#, ["above"]),
        ("under", #"\underlinesegment{x^2}"#, ["below"]),
        ("above-under", #"\overlinesegment{\underlinesegment{x^2}}"#, ["above", "below"]),
        ("under-above", #"\underlinesegment{\overlinesegment{x^2}}"#, ["below", "above"]),
        ("radical-above", #"\sqrt{\overlinesegment{x^2}}"#, ["above"]),
        ("radical-under", #"\sqrt{\underlinesegment{x^2}}"#, ["below"]),
        ("denominator-under", #"\frac{1}{\underlinesegment{x^2}}"#, ["below"]),
        ("outer-script", #"{\scriptstyle\overlinesegment{x^2}}"#, ["above"]),
        ("inner-display", #"\underlinesegment{{\displaystyle x^2}}"#, ["below"]),
        ("inner-text", #"\overlinesegment{{\textstyle x^2}}"#, ["above"])
    ]
    let evidence = try M12Contract.evidenceDirectory(cohort: "segmentShift")
    var sourceCalls = 0, coreCalls = 0
    var ledger: [[String: Any]] = []
    for (id, text, placements) in controls {
        for mode in [MathMode.inline, .display] {
            let stem = id + "." + mode.rawValue
            let request = try CompileRequest(sources: .init(primary: .init(
                key: .init(documentID: "M12.segmentShift." + id, revision: 2), text: text,
                profile: W23Contract.sourceProfile)), registry: registry.identity, mode: mode)
            let requestData = try InspectionEncoding.encode(request)
            try requestData.write(to: evidence.appendingPathComponent(stem + ".REQUEST.json"), options: .withoutOverwriting)
            try JSONSerialization.data(withJSONObject: ["id": id, "mode": mode.rawValue,
                "policyRevision": CoreExporter.presentationRevision, "requestSHA256": M12Contract.sha(requestData),
                "nextStage": "source"], options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".PREENTRY.json"), options: .withoutOverwriting)
            sourceCalls += 1
            let source = try compiler.compile(request), sourceData = try InspectionEncoding.encode(source)
            try sourceData.write(to: evidence.appendingPathComponent(stem + ".SOURCE.json"), options: .withoutOverwriting)
            guard case .compiled(let document) = source else {
                throw ContractError.invalid("Segment shift source control did not compile: " + stem)
            }
            coreCalls += 1
            let outcome = try emitter.export(document, target: .presentationW23)
            let outcomeSHA = try M12Contract.save(outcome, to: evidence, name: stem + ".Presentation.json")
            let bundle = try M12Contract.exported(outcome)
            #expect(bundle.notation == document && bundle.css == exactCSS)
            #expect(bundle.stylesheetRevision == CoreExporter.presentationRevision)
            let xml = try XMLDocument(xmlString: bundle.markup)
            #expect(try xml.nodes(forXPath: "/*/@data-rhoe-presentation").first?.stringValue == CoreExporter.presentationRevision)
            // An XPath attribute node-set is not our document-order traversal.
            // Keep the intended sequence, and prove it against both real trees.
            let segments = M12Contract.xmlElementsPreorder(xml).filter {
                $0.sm02Attribute(forName: "class")?.stringValue == "rhoe-w23-segment"
            }
            let originalSegments = try M12Contract.notationPreorder(document).filter {
                $0.decorationIntent.map { [.overlinesegment, .underlinesegment].contains($0.kind) } ?? false
            }
            let xmlPlacements = segments.map { $0.sm02Attribute(forName: "data-placement")?.stringValue ?? "<missing>" }
            let originalPlacements = originalSegments.map { $0.decorationIntent?.kind.placement == .above ? "above" : "below" }
            let xmlOwners = segments.map { $0.sm02Attribute(forName: "data-node")?.stringValue ?? "<missing>" }
            let originalOwners = originalSegments.map { String($0.id.rawValue) }
            let segmentOwnerIDs = Set(originalSegments.map(\.id))
            #expect(originalPlacements == placements && xmlPlacements == placements)
            #expect(segments.count == originalSegments.count && xmlOwners == originalOwners)
            var parentByID: [NodeID: NodeID] = [:]
            for node in document.draft.nodes { for child in node.kind.children { parentByID[child] = node.id } }
            for (element, original) in zip(segments, originalSegments) {
                let expectedOrigin = String(decoding: try InspectionEncoding.encode(original.origin), as: UTF8.self)
                #expect(element.sm02Attribute(forName: "data-origin")?.stringValue == expectedOrigin)
                #expect(element.sm02Attribute(forName: "data-decoration-kind")?.stringValue == original.decorationIntent?.kind.rawValue)
                let nuclei = (element.children ?? []).filter {
                    ($0 as? XMLElement)?.sm02Attribute(forName: "class")?.stringValue == "rhoe-w23-segment-nucleus"
                }
                #expect(nuclei.count == 1)
                let nucleus = try #require(nuclei.first as? XMLElement)
                guard case .group(let bodyID) = original.kind else { throw ContractError.invalid("Original segment lost its typed body") }
                let nucleusBodyOwners = (nucleus.children ?? []).map {
                    ($0 as? XMLElement)?.sm02Attribute(forName: "data-node")?.stringValue ?? "<non-element-or-missing>"
                }
                #expect(nucleusBodyOwners == [String(bodyID.rawValue)])
                var xmlParent = element.parent
                while let parent = xmlParent,
                      (parent as? XMLElement)?.sm02Attribute(forName: "class")?.stringValue != "rhoe-w23-segment" {
                    xmlParent = parent.parent
                }
                var originalParent = parentByID[original.id]
                while let parent = originalParent, !segmentOwnerIDs.contains(parent) {
                    originalParent = parentByID[parent]
                }
                let xmlParentOwner = (xmlParent as? XMLElement)?.sm02Attribute(forName: "data-node")?.stringValue
                #expect(xmlParentOwner == originalParent.map { String($0.rawValue) })
            }
            #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == text)
            for node in document.draft.nodes {
                #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
            }
            let terminal: [String: Any] = ["id": id, "mode": mode.rawValue,
                "sourceOutcomeSHA256": M12Contract.sha(sourceData), "presentationSHA256": outcomeSHA,
                "policyRevision": CoreExporter.presentationRevision, "CSSSHA256": M12Contract.sha(Data(bundle.css.utf8)),
                "originalPlacements": originalPlacements, "xmlPlacements": xmlPlacements,
                "originalSegmentOwners": originalOwners, "xmlSegmentOwners": xmlOwners,
                "originalDocumentRetained": bundle.notation == document,
                "frameworkAssertionsAreSeparate": true, "computedShift": "notRun", "browser": "notRun", "native": "notRun"]
            try JSONSerialization.data(withJSONObject: terminal, options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
            ledger.append(terminal)
        }
    }
    #expect(ledger.count == 20 && sourceCalls == 20 && coreCalls == 20)
    try JSONSerialization.data(withJSONObject: ledger, options: [.sortedKeys])
        .write(to: evidence.appendingPathComponent("LEDGER.json"), options: .withoutOverwriting)
    let counts: [String: Any] = ["newSourceCalls": sourceCalls, "CoreCalls": coreCalls, "lanes": ledger.count,
        "policyRevision": CoreExporter.presentationRevision, "CSSSHA256": M12Contract.sha(Data(exactCSS.utf8)),
        "evidenceDirectory": evidence.path, "computedShift": "notRun", "browserRuns": 0, "nativeRuns": 0]
    let data = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
    try data.write(to: evidence.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
    print("M12_SEGMENT_SHIFT_METHOD_COUNTS=" + String(decoding: data, as: UTF8.self))
}

@Test func m12CommonSourceRequiresExactProfileProducerRegistryAndExplicitTarget() throws {
    let registry = try RegistrySnapshot.w23CommonSource()
    let emitter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    #expect(registry.isW23CommonSource && registry.manifest.schemaVersion == 9)
    #expect(registry.identity == (try W23Contract.sourceRegistry))
    #expect(emitter.producerRevision(for: .presentationW23) == CoreExporter.presentationRevision)
    #expect(emitter.producerRevision(for: .candidate2025) == nil)
    #expect(emitter.producerRevision(for: .convergenceW19) == nil)

    let (_, original) = try #require(M12Contract.cases().first { $0.0.id == "k1-overlinesegment-short" && $0.0.mode == .inline })
    let retained = try original.document
    // Adversarial structural fixtures test rejection only. These are never
    // presented as source-compiled W23 documents or positive source evidence.
    func rebound(profile: SourceProfile, producer: NotationProducer) throws -> ValidatedNotationDocument {
        func source(_ old: SourceDocument) -> SourceDocument {
            .init(key: old.key, text: old.text, profile: profile)
        }
        let draft = retained.draft
        return try .init(.init(sources: .init(primary: source(draft.sources.primary), definitions: draft.sources.definitions.map(source)),
            registry: registry.identity, mode: draft.mode, producer: producer, root: draft.root,
            nodes: draft.nodes, atomContractRevision: draft.atomContractRevision), budgets: retained.budgets)
    }
    func rejected(_ document: ValidatedNotationDocument, target: CoreTarget = .presentationW23) throws {
        guard case .unsupported(let errors) = try emitter.export(document, target: target) else {
            throw ContractError.invalid("W23 source/target mismatch was accepted")
        }
        #expect(errors.first?.code == .resourceMismatch)
    }
    try rejected(retained) // Original registry may not borrow the common selector.
    try rejected(rebound(profile: .katex019, producer: .compatibilityCompiler(revision: W23Contract.compilerProducer)))
    try rejected(rebound(profile: .katex0191, producer: retained.draft.producer))
    try rejected(rebound(profile: .katex0191, producer: .manualContractFixture(id: "M12.guard-only")))
    let wrongTargetFixture = try rebound(profile: .katex0191, producer: .compatibilityCompiler(revision: W23Contract.compilerProducer))
    try rejected(wrongTargetFixture, target: .candidate2025)
    try rejected(wrongTargetFixture, target: .convergenceW19)
    print("M12_COMMON_GUARD_METHOD_COUNTS={\"newSourceCalls\":0,\"retainedOriginalInputs\":1,\"adversarialStructuralRebindings\":4,\"CoreCalls\":6,\"positiveW23SourceClaims\":0,\"browserRuns\":0,\"nativeRuns\":0}")
}

@Test func m12RealCommonCompiler48PreservesWholeLogicalTreesAndExportsExplicitPresentation() throws {
    // Source dependencies: B2f00773af471a0e4c6ea08894ec0ffa5111410c9 and
    // E ordinary-display Model binding eef3310c325cfe7394c95b703284909382a739ab.
    // These are real compiler calls, separate from the retained-IR240call method.
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    guard compiler.producerRevision == W23Contract.compilerProducer else {
        throw ContractError.invalid("M12 common48 requires the actual released B common compiler; no retained IR substitution")
    }
    let emitter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let evidence = try M12Contract.evidenceDirectory(cohort: "common48")
    var sourceCalls = 0, coreCalls = 0, segments = 0, gaps = 0
    var ledger: [[String: Any]] = []
    for (row, original) in try M12Contract.cases() {
        let retained = try original.document, oldSource = original.request.sources.primary
        guard original.request.sources.definitions.isEmpty else { throw ContractError.invalid("Original48 definition sources changed") }
        // The underlying document text/key/mode is unchanged; profile and exact
        // registry deliberately differ. SourceDocument identity includes profile.
        let request = try CompileRequest(sources: .init(primary: .init(key: oldSource.key, text: oldSource.text,
            profile: W23Contract.sourceProfile)), registry: registry.identity,
            mode: original.request.mode, budgets: original.request.budgets)
        #expect(request != original.request && request.sources.primary.key == oldSource.key)
        let stem = row.id + "." + row.mode.rawValue
        let requestData = try InspectionEncoding.encode(request)
        try requestData.write(to: evidence.appendingPathComponent(stem + ".REQUEST.json"), options: .withoutOverwriting)
        try JSONSerialization.data(withJSONObject: ["id": row.id, "mode": row.mode.rawValue,
            "originalRowSHA256": row.originalRow.sha256, "actualRequestSHA256": M12Contract.sha(requestData),
            "nextStage": "source"], options: [.sortedKeys])
            .write(to: evidence.appendingPathComponent(stem + ".PREENTRY.json"), options: .withoutOverwriting)
        sourceCalls += 1
        let outcome = try compiler.compile(request), outcomeData = try InspectionEncoding.encode(outcome)
        try outcomeData.write(to: evidence.appendingPathComponent(stem + ".SOURCE.json"), options: .withoutOverwriting)
        guard case .compiled(let document) = outcome else {
            try JSONSerialization.data(withJSONObject: ["id": row.id, "mode": row.mode.rawValue,
                "sourceDisposition": "rejected", "sourceOutcomeSHA256": M12Contract.sha(outcomeData),
                "Core": "notRun", "browser": "notRun", "native": "notRun"], options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
            throw ContractError.invalid("Actual common48 source rejected; whole outcome retained: " + stem)
        }
        #expect(document.schemaVersion == FeatureContract.schemaVersion && document.draft.registry == registry.identity)
        #expect(document.draft.producer == .compatibilityCompiler(revision: W23Contract.compilerProducer))
        #expect(document.draft.sources == request.sources && document.draft.mode == request.mode && document.budgets == request.budgets)
        let sameNodes = try InspectionEncoding.encode(document.draft.nodes) == InspectionEncoding.encode(retained.draft.nodes)
        #expect(sameNodes && document.draft.root == retained.draft.root)
        coreCalls += 1; let current = try emitter.export(document, target: .presentationW23)
        let currentSHA = try M12Contract.save(current, to: evidence, name: stem + ".Presentation.json")
        guard case .exported(let bundle) = current else {
            let disposition: String
            switch current {
            case .unavailable: disposition = "unavailable"
            case .unsupported: disposition = "unsupported"
            case .failed: disposition = "failed"
            case .exported: disposition = "exported"
            }
            try JSONSerialization.data(withJSONObject: ["id": row.id, "mode": row.mode.rawValue,
                "sourceDisposition": "compiled", "emitterDisposition": disposition,
                "presentationSHA256": currentSHA, "browser": "notRun", "native": "notRun"], options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
            throw ContractError.invalid("Actual common48 Presentation did not export; whole outcome retained: " + stem)
        }
        #expect(bundle.notation == document && bundle.coreSnapshot == .presentationW23 && bundle.coreSnapshot.classification == .presentation)
        #expect(bundle.css == CoreFeatureCarriers.presentationCSS && bundle.stylesheetRevision == CoreExporter.presentationRevision)
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation'][@encoding='application/x-tex']").first?.stringValue?.utf8.elementsEqual(oldSource.text.utf8) == true)
        for node in document.draft.nodes {
            #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1)
        }
        for (target, name) in [(CoreTarget.candidate2025, "LegacyTarget"), (.convergenceW19, "ConvergenceTarget")] {
            coreCalls += 1; let refused = try emitter.export(document, target: target)
            _ = try M12Contract.save(refused, to: evidence, name: stem + "." + name + ".json")
            guard case .unsupported(let errors) = refused else {
                try JSONSerialization.data(withJSONObject: ["id": row.id, "mode": row.mode.rawValue,
                    "sourceDisposition": "compiled", "emitterDisposition": "exported",
                    "oldTargetIsolation": "failed", "target": target.rawValue,
                    "actualOldTargetOutcomeFile": stem + "." + name + ".json",
                    "browser": "notRun", "native": "notRun"], options: [.sortedKeys])
                    .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
                throw ContractError.invalid("Common source was relabelled as an old Core target")
            }
            #expect(errors.first?.code == .resourceMismatch)
        }
        if row.family == "lineSegment" { segments += 1 } else { gaps += 1 }
        let terminal: [String: Any] = ["id": row.id, "mode": row.mode.rawValue, "sourceDisposition": "compiled",
            "emitterDisposition": "exported", "sourceOutcomeSHA256": M12Contract.sha(outcomeData),
            "presentationSHA256": currentSHA, "wholeOriginalNodeOriginBytesEqual": sameNodes,
            "oldTargetsRefused": true, "frameworkAssertionsAreSeparate": true, "browser": "notRun", "native": "notRun"]
        try JSONSerialization.data(withJSONObject: terminal, options: [.sortedKeys])
            .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
        ledger.append(terminal)
    }
    #expect(ledger.count == 48 && segments == 32 && gaps == 16)
    try JSONSerialization.data(withJSONObject: ledger, options: [.sortedKeys])
        .write(to: evidence.appendingPathComponent("LEDGER.json"), options: .withoutOverwriting)
    let counts: [String: Any] = ["newSourceCalls": sourceCalls, "CoreCalls": coreCalls, "compiledAndExportedLanes": ledger.count,
        "segmentLanes": segments, "gapLanes": gaps, "browserRuns": 0, "nativeRuns": 0,
        "evidenceDirectory": evidence.path, "sourceDependency": "2f00773af471a0e4c6ea08894ec0ffa5111410c9",
        "sharedModelDependency": "eef3310c325cfe7394c95b703284909382a739ab",
        "policyRevision": CoreExporter.presentationRevision,
        "CSSSHA256": M12Contract.sha(Data(CoreFeatureCarriers.presentationCSS.utf8))]
    let data = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
    try data.write(to: evidence.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
    print("M12_COMMON48_METHOD_COUNTS=" + String(decoding: data, as: UTF8.self))
}

@Test func m12AuthoredStylesResetCrampingOnlyAtOriginalOwners() throws {
    let registry = try RegistrySnapshot.w23CommonSource(), compiler = TeXCompiler(registry: registry)
    guard compiler.producerRevision == W23Contract.compilerProducer else {
        throw ContractError.invalid("Authored shift controls require the actual common compiler")
    }
    let emitter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    let exactCSS = try String(contentsOf: M12Contract.root.appendingPathComponent("Research/MathML/M12/Proposal07/presentation.css"), encoding: .utf8)
    #expect(CoreExporter.presentationRevision == "W23.M12.presentation.v3")
    #expect(exactCSS.components(separatedBy: "math-shift:").count == 3)
    #expect(exactCSS.contains("[data-rhoe-authored-style] { math-shift: normal; }"))
    #expect(exactCSS.contains(".rhoe-w23-segment[data-placement=\"above\"] > .rhoe-w23-segment-nucleus { math-shift: compact; }"))
    typealias Control = (id: String, text: String, style: MathStyle?, command: String?)
    var controls: [Control] = []
    for (style, command) in [(MathStyle.display, #"\displaystyle"#), (.text, #"\textstyle"#),
                              (.script, #"\scriptstyle"#), (.scriptScript, #"\scriptscriptstyle"#)] {
        let scoped = "{" + command + " x^2}"
        let nested = "{" + command + #" \underlinesegment{x^2}+\overlinesegment{y^2}}"#
        for (context, text) in [
            ("above", "\\overlinesegment{" + scoped + "}"),
            ("under", "\\underlinesegment{" + scoped + "}"),
            ("radical-under", "\\sqrt{\\underlinesegment{" + scoped + "}}"),
            ("denominator-under", "\\frac{1}{\\underlinesegment{" + scoped + "}}"),
            ("nested", "\\overlinesegment{" + nested + "}")
        ] {
            controls.append((style.rawValue + "." + context, text, style, command))
        }
    }
    // Generated fraction/cell/style wrappers must not acquire authored markers.
    // These are real source controls, with no authored node.mathStyle.
    controls += [
        ("generated-fraction", #"\overlinesegment{\dfrac{x^2}{y^2}}"#, nil, nil),
        ("generated-under", #"\sqrt{\underlinesegment{\tfrac{x^2}{y^2}}}"#, nil, nil),
        ("generated-table", #"\begin{matrix}x^2\\y^2\end{matrix}"#, nil, nil),
        ("generated-above-table", #"\overlinesegment{\begin{matrix}x^2\\y^2\end{matrix}}"#, nil, nil)
    ]
    let evidence = try M12Contract.evidenceDirectory(cohort: "authoredShift")
    var sourceCalls = 0, coreCalls = 0, authoredLanes = 0, generatedLanes = 0, unmarkedGeneratedStyles = 0
    var ledger: [[String: Any]] = []
    for control in controls {
        for mode in [MathMode.inline, .display] {
            let stem = control.id + "." + mode.rawValue
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(
                documentID: "M12.authoredShift." + control.id, revision: 1), text: control.text,
                profile: W23Contract.sourceProfile)), registry: registry.identity, mode: mode)
            let requestData = try InspectionEncoding.encode(request)
            try requestData.write(to: evidence.appendingPathComponent(stem + ".REQUEST.json"), options: .withoutOverwriting)
            try JSONSerialization.data(withJSONObject: ["id": control.id, "mode": mode.rawValue,
                "policyRevision": CoreExporter.presentationRevision, "requestSHA256": M12Contract.sha(requestData),
                "nextStage": "source"], options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".PREENTRY.json"), options: .withoutOverwriting)
            sourceCalls += 1
            let sourceOutcome = try compiler.compile(request), sourceData = try InspectionEncoding.encode(sourceOutcome)
            try sourceData.write(to: evidence.appendingPathComponent(stem + ".SOURCE.json"), options: .withoutOverwriting)
            guard case .compiled(let document) = sourceOutcome else {
                throw ContractError.invalid("Authored shift source did not compile: " + stem)
            }
            let original = try M12Contract.notationPreorder(document)
            let authored = original.filter { $0.mathStyle != nil }
            let metadata = try InspectionEncoding.encode(authored)
            try metadata.write(to: evidence.appendingPathComponent(stem + ".AUTHORED_NODES.json"), options: .withoutOverwriting)
            if let style = control.style {
                authoredLanes += 1
                #expect(authored.count == 1 && authored.first?.mathStyle == style)
                let command = try #require(control.command)
                for node in authored {
                    #expect(node.origin.recipeID == "style:" + command)
                    let slices = try node.origin.spans.map { try document.draft.sources.primary.slice($0) }
                    #expect(slices.contains { $0.hasPrefix(command) })
                }
            } else {
                generatedLanes += 1
                #expect(authored.isEmpty)
            }
            coreCalls += 1
            let outcome = try emitter.export(document, target: .presentationW23)
            let outcomeSHA = try M12Contract.save(outcome, to: evidence, name: stem + ".Presentation.json")
            let bundle = try M12Contract.exported(outcome)
            #expect(bundle.notation == document && bundle.css == exactCSS)
            #expect(bundle.stylesheetRevision == CoreExporter.presentationRevision && bundle.resourceDependencies.isEmpty)
            let elements = M12Contract.xmlElementsPreorder(try XMLDocument(xmlString: bundle.markup))
            let markers = elements.filter { $0.sm02Attribute(forName: "data-rhoe-authored-style") != nil }
            let actualOwners = markers.map { $0.sm02Attribute(forName: "data-node")?.stringValue ?? "<missing>" }
            let expectedOwners = authored.map { String($0.id.rawValue) }
            #expect(markers.count == authored.count && actualOwners == expectedOwners)
            for (element, node) in zip(markers, authored) {
                let style = try #require(node.mathStyle)
                let expectedOrigin = String(decoding: try InspectionEncoding.encode(node.origin), as: UTF8.self)
                #expect(element.localName == "mstyle")
                #expect(element.sm02Attribute(forName: "data-rhoe-authored-style")?.stringValue == style.rawValue)
                #expect(element.sm02Attribute(forName: "data-origin")?.stringValue == expectedOrigin)
                #expect(element.sm02Attribute(forName: "displaystyle")?.stringValue == (style == .display ? "true" : "false"))
                #expect(element.sm02Attribute(forName: "scriptlevel")?.stringValue == (style == .script ? "1" : style == .scriptScript ? "2" : "0"))
            }
            for node in original {
                let owned = elements.filter { $0.sm02Attribute(forName: "data-node")?.stringValue == String(node.id.rawValue) }
                #expect(owned.count == 1)
                #expect(owned.first?.sm02Attribute(forName: "data-rhoe-authored-style")?.stringValue == node.mathStyle?.rawValue)
            }
            for element in elements where element.localName == "mstyle" && element.sm02Attribute(forName: "data-node") == nil {
                #expect(element.sm02Attribute(forName: "data-rhoe-authored-style") == nil)
                if control.style == nil { unmarkedGeneratedStyles += 1 }
            }
            let nuclei = elements.filter { $0.sm02Attribute(forName: "class")?.stringValue == "rhoe-w23-segment-nucleus" }
            #expect(nuclei.allSatisfy { $0.sm02Attribute(forName: "data-rhoe-authored-style") == nil })
            let tex = elements.filter { $0.localName == "annotation" && $0.sm02Attribute(forName: "encoding")?.stringValue == "application/x-tex" }
            #expect(tex.count == 1 && tex.first?.stringValue?.utf8.elementsEqual(control.text.utf8) == true)
            let terminal: [String: Any] = ["id": control.id, "mode": mode.rawValue,
                "sourceOutcomeSHA256": M12Contract.sha(sourceData), "presentationSHA256": outcomeSHA,
                "authoredNodesSHA256": M12Contract.sha(metadata), "originalAuthoredOwners": expectedOwners,
                "actualMarkerOwners": actualOwners, "policyRevision": CoreExporter.presentationRevision,
                "CSSSHA256": M12Contract.sha(Data(bundle.css.utf8)), "frameworkAssertionsAreSeparate": true,
                "computedShift": "notRun", "browser": "notRun", "native": "notRun"]
            try JSONSerialization.data(withJSONObject: terminal, options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
            ledger.append(terminal)
        }
    }
    #expect(ledger.count == 48 && sourceCalls == 48 && coreCalls == 48)
    #expect(authoredLanes == 40 && generatedLanes == 8 && unmarkedGeneratedStyles > 0)
    try JSONSerialization.data(withJSONObject: ledger, options: [.sortedKeys])
        .write(to: evidence.appendingPathComponent("LEDGER.json"), options: .withoutOverwriting)
    let counts: [String: Any] = ["newSourceCalls": sourceCalls, "CoreCalls": coreCalls, "lanes": ledger.count,
        "authoredStyleLanes": authoredLanes, "generatedWrapperLanes": generatedLanes,
        "unmarkedGeneratedStyles": unmarkedGeneratedStyles, "policyRevision": CoreExporter.presentationRevision,
        "CSSSHA256": M12Contract.sha(Data(exactCSS.utf8)), "evidenceDirectory": evidence.path,
        "browserRuns": 0, "nativeRuns": 0, "frameworkAssertionsAreSeparate": true]
    let data = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
    try data.write(to: evidence.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
    print("M12_AUTHORED_STYLE_SHIFT_METHOD_COUNTS=" + String(decoding: data, as: UTF8.self))
}

/// Public-DTO structural emitter controls only. The required compiler tag is
/// synthetic here; no TeX compiler, raw scanner, browser or native job is run.
private enum M12RawStructural {
    static func single(value: String = "p=50%", attributes: [RawDataAttribute]? = nil,
                       script: Bool = false, budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let key = SourceKey(documentID: "M12.raw.structural.single", revision: 1)
        func span(_ a: Int, _ b: Int) -> SourceSpan { .init(source: key, start: a, end: b) }
        let source = SourceDocument(key: key, text: #"\htmlData{p=50%}{x}"#, profile: RawDataContract.sourceProfile)
        let body = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic),
            origin: .init(spans: [span(17, 18)]))
        let record = RawDataAnnotation(invocation: span(0, 9), rawArgument: span(9, 16), rawContent: span(10, 15),
            value: value, attributes: try attributes ?? [.init(name: "data-p", value: "50%")])
        let wrapper = NotationNode(id: .init(rawValue: 2), kind: .row([body.id]),
            origin: .init(spans: [span(0, 19)], recipeID: RawDataContract.wrapperRecipeID), rawDataAnnotation: record)
        var nodes = [body, wrapper], root = wrapper.id
        if script {
            let style = NotationNode(id: .init(rawValue: 3), kind: .group(wrapper.id),
                origin: .init(spans: [span(0, 19)]), mathStyle: .script)
            nodes.append(style); root = style.id
        }
        return try .init(.init(sources: .init(primary: source), registry: RawDataContract.sourceRegistry,
            mode: .inline, producer: .compatibilityCompiler(revision: RawDataContract.compilerProducer),
            root: root, nodes: nodes, atomContractRevision: FeatureContract.revision), budgets: budgets)
    }
    static func nested() throws -> ValidatedNotationDocument {
        let key = SourceKey(documentID: "M12.raw.structural.nested", revision: 1)
        func span(_ a: Int, _ b: Int) -> SourceSpan { .init(source: key, start: a, end: b) }
        let source = SourceDocument(key: key, text: #"\htmlData{a=1}{\htmlData{b=2}{x}}"#, profile: RawDataContract.sourceProfile)
        let body = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic),
            origin: .init(spans: [span(30, 31)]))
        let inner = try NotationNode(id: .init(rawValue: 2), kind: .row([body.id]),
            origin: .init(spans: [span(15, 32)], recipeID: RawDataContract.wrapperRecipeID),
            rawDataAnnotation: .init(invocation: span(15, 24), rawArgument: span(24, 29), rawContent: span(25, 28),
                value: "b=2", attributes: [.init(name: "data-b", value: "2")]))
        let outer = try NotationNode(id: .init(rawValue: 3), kind: .row([inner.id]),
            origin: .init(spans: [span(0, 33)], recipeID: RawDataContract.wrapperRecipeID),
            rawDataAnnotation: .init(invocation: span(0, 9), rawArgument: span(9, 14), rawContent: span(10, 13),
                value: "a=1", attributes: [.init(name: "data-a", value: "1")]))
        return try .init(.init(sources: .init(primary: source), registry: RawDataContract.sourceRegistry, mode: .inline,
            producer: .compatibilityCompiler(revision: RawDataContract.compilerProducer), root: outer.id,
            nodes: [body, inner, outer], atomContractRevision: FeatureContract.revision))
    }
    static func spacing(annotated: Bool) throws -> ValidatedNotationDocument {
        let key = SourceKey(documentID: annotated ? "M12.raw.structural.spacing" : "M12.raw.structural.plain", revision: 1)
        func span(_ a: Int, _ b: Int) -> SourceSpan { .init(source: key, start: a, end: b) }
        let text = annotated ? #"x\htmlData{p=50%}{+y}"# : "x+y"
        let source = SourceDocument(key: key, text: text, profile: RawDataContract.sourceProfile)
        let x = NotationNode(id: .init(rawValue: 1), kind: .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), origin: .init(spans: [span(0, 1)]))
        let plus = NotationNode(id: .init(rawValue: 2), kind: .atom(text: "+", role: .symbol, atomClass: .binary, variant: .normal), origin: .init(spans: [span(annotated ? 18 : 1, annotated ? 19 : 2)]))
        let y = NotationNode(id: .init(rawValue: 3), kind: .atom(text: "y", role: .identifier, atomClass: .ordinary, variant: .italic), origin: .init(spans: [span(annotated ? 19 : 2, annotated ? 20 : 3)]))
        var nodes = [x, plus, y]
        let root: NodeID
        if annotated {
            let body = NotationNode(id: .init(rawValue: 4), kind: .row([plus.id, y.id]), origin: .init(spans: [span(18, 20)]))
            let wrapper = try NotationNode(id: .init(rawValue: 5), kind: .row([body.id]),
                origin: .init(spans: [span(1, 21)], recipeID: RawDataContract.wrapperRecipeID),
                rawDataAnnotation: .init(invocation: span(1, 10), rawArgument: span(10, 17), rawContent: span(11, 16),
                    value: "p=50%", attributes: [.init(name: "data-p", value: "50%")]))
            let row = NotationNode(id: .init(rawValue: 6), kind: .row([x.id, wrapper.id]), origin: .init(spans: [span(0, 21)]))
            nodes += [body, wrapper, row]; root = row.id
        } else {
            let row = NotationNode(id: .init(rawValue: 4), kind: .row([x.id, plus.id, y.id]), origin: .init(spans: [span(0, 3)]))
            nodes.append(row); root = row.id
        }
        return try .init(.init(sources: .init(primary: source), registry: RawDataContract.sourceRegistry, mode: .inline,
            producer: .compatibilityCompiler(revision: RawDataContract.compilerProducer), root: root,
            nodes: nodes, atomContractRevision: FeatureContract.revision))
    }
    static func export(_ document: ValidatedNotationDocument, target: CoreTarget = .presentationW23) throws -> CoreExportOutcome {
        try CoreExporter(registry: .w23RawDataLiteral(), middleSpacing: .classlessMiddle).export(document, target: target)
    }
    static let xpath = "//*[local-name()='annotation'][@encoding='application/vnd.rhoe.raw-data+json;version=1']"
}

@Test func m12RawStructuralPublicDTOJSONIsEscapedOrderedByteExactAndInert() throws {
    let attrs = try [RawDataAttribute(name: "data-é", value: "<script>&\"'"),
        .init(name: "data-e\u{301}", value: "two"), .init(name: "data-style", value: "background:url(https://invalid.example/x)"),
        .init(name: "data-src", value: "javascript:inert")]
    let document = try M12RawStructural.single(value: "<tag>&\"'", attributes: attrs)
    let bundle = try M12Contract.exported(M12RawStructural.export(document))
    #expect(bundle.notation == document && bundle.coreSnapshot.classification == .presentation)
    #expect(bundle.css == CoreFeatureCarriers.presentationCSS && bundle.resourceDependencies.isEmpty)
    let xml = try XMLDocument(xmlString: bundle.markup), records = try xml.nodes(forXPath: M12RawStructural.xpath)
    let text = try #require(records.first?.stringValue), owner = try #require(records.first as? XMLElement)
    let actual = try JSONDecoder().decode(RawDataAnnotation.self, from: Data(text.utf8))
    let expected = try #require(document.draft.nodes.first(where: { $0.rawDataAnnotation != nil })?.rawDataAnnotation)
    #expect(records.count == 1 && owner.sm02Attribute(forName: "data-owner-node")?.stringValue == "2")
    #expect(actual == expected && actual.attributes == attrs && actual.attributes[0] != actual.attributes[1])
    for name in attrs.map(\.name) { #expect(try xml.nodes(forXPath: "//*[@*[name()='" + name + "']]").isEmpty) }
    #expect(try xml.nodes(forXPath: "//*[local-name()='script' or local-name()='img' or local-name()='svg']").isEmpty)
    #expect(try xml.nodes(forXPath: "//*[@data-node='2']").count == 1)
    #expect(try xml.nodes(forXPath: "//*[local-name()='annotation'][@encoding='application/x-tex']").first?.stringValue == document.draft.sources.primary.text)
}

@Test func m12RawStructuralNestedOwnersStyleAndTransparentBinarySpacingAreRetained() throws {
    let nested = try M12RawStructural.nested(), bundle = try M12Contract.exported(M12RawStructural.export(nested))
    let xml = try XMLDocument(xmlString: bundle.markup), raw = try xml.nodes(forXPath: M12RawStructural.xpath)
    #expect(raw.count == 2)
    #expect(raw.compactMap { ($0 as? XMLElement)?.sm02Attribute(forName: "data-owner-node")?.stringValue } == ["2", "3"])
    for (node, output) in zip(nested.draft.nodes.filter({ $0.rawDataAnnotation != nil }), raw) {
        let text = try #require(output.stringValue)
        #expect(try JSONDecoder().decode(RawDataAnnotation.self, from: Data(text.utf8)) == node.rawDataAnnotation)
    }
    let styled = try M12Contract.exported(M12RawStructural.export(M12RawStructural.single(script: true)))
    #expect(try XMLDocument(xmlString: styled.markup).nodes(forXPath: "//*[local-name()='mstyle'][@scriptlevel='1']").count == 1)
    let with = try M12Contract.exported(M12RawStructural.export(M12RawStructural.spacing(annotated: true)))
    let without = try M12Contract.exported(M12RawStructural.export(M12RawStructural.spacing(annotated: false)))
    func spaces(_ text: String) throws -> [String] {
        try XMLDocument(xmlString: text).nodes(forXPath: "//*[local-name()='mspace']/@data-tex-mu").compactMap(\.stringValue)
    }
    #expect(try spaces(with.markup) == spaces(without.markup))
    #expect(try spaces(with.markup) == ["4", "4"])
}

@Test func m12RawStructuralOldTargetsRefuseMetadataAndAnnotationConsumesOutputBudget() throws {
    let document = try M12RawStructural.single(), record = try #require(document.draft.nodes.last?.rawDataAnnotation)
    for target in [CoreTarget.candidate2025, .convergenceW19] {
        guard case .unsupported(let errors) = try M12RawStructural.export(document, target: target) else {
            throw ContractError.invalid("Historical Core target dropped raw metadata")
        }
        #expect(errors.first?.code == .unsupportedFeature && errors.first?.featureID == "presentation-raw-data-literal")
        #expect(errors.first?.spans == [record.invocation, record.rawArgument, record.rawContent])
    }
    let common = CoreExporter(registry: try .w23CommonSource(), middleSpacing: .classlessMiddle)
    guard case .unsupported(let mismatch) = try common.export(document, target: .presentationW23) else {
        throw ContractError.invalid("Main registry borrowed the raw pilot")
    }
    #expect(mismatch.first?.code == .resourceMismatch)
    let bounded = try M12RawStructural.single(budgets: .init(drawOperations: 5))
    guard case .failed(let errors) = try M12RawStructural.export(bounded) else {
        throw ContractError.invalid("Raw JSON annotation did not count against the element budget")
    }
    #expect(errors.first?.code == .resourceExhausted && errors.first?.message.contains("annotation element") == true)
}

@Test func m12RealRawCompilerToPresentationPreservesLiteralMetadataSpansAndTransparentMath() throws {
    // Actual public B compiler input, distinct from all structural DTO controls.
    // Raw pilot evidence remains separate from Main publication/native cards.
    let registry = try RegistrySnapshot.w23RawDataLiteral(), compiler = TeXCompiler(registry: registry)
    guard compiler.producerRevision == RawDataContract.compilerProducer else {
        throw ContractError.invalid("Raw source/Core controls require the actual released literal compiler")
    }
    let emitter = CoreExporter(registry: registry, middleSpacing: .classlessMiddle)
    typealias ExpectedRaw = (literal: String, attributes: [RawDataAttribute])
    func expected(_ literal: String, _ pairs: [(String, String)]) throws -> ExpectedRaw {
        (literal, try pairs.map { try RawDataAttribute(name: $0.0, value: $0.1) })
    }
    let p50 = try expected("p=50%", [("data-p", "50%")])
    let p1 = try expected("p=1", [("data-p", "1")])
    let q20 = try expected("q=20%", [("data-q", "20%")])
    let test50 = try expected("test=50%", [("data-test", "50%")])
    let inertLiteral = #"html=<script>"&'</script>,style=background:url(javascript:inert),src=javascript:inert,onclick=evil()"#
    let inert = try expected(inertLiteral, [("data-html", #"<script>"&'</script>"#),
        ("data-style", "background:url(javascript:inert)"), ("data-src", "javascript:inert"), ("data-onclick", "evil()")])
    let orderedLiteral = "é=one,e\u{301}=two,é=last,comma=x{,}y,eq=a=b,html=<script>50%</script>"
    let ordered = try expected(orderedLiteral, [("data-é", "last"), ("data-e\u{301}", "two"),
        ("data-comma", "x,y"), ("data-eq", "a=b"), ("data-html", "<script>50%</script>")])
    let controls: [(id: String, text: String, plain: String, metadata: [ExpectedRaw])] = [
        ("percent", #"\htmlData{p=50%}{x}"#, "x", [p50]),
        ("binary-prefix", #"x\htmlData{p=50%}{+y}"#, "x+y", [p50]),
        ("binary-suffix", #"\htmlData{p=1}{x+}y"#, "x+y", [p1]),
        ("authored-group", #"\htmlData{p=1}{{x+}}y"#, "{x+}y", [p1]),
        ("inert-escaping", "\\htmlData{" + inertLiteral + "}{a<b}", "a<b", [inert]),
        ("ordered-unicode", "\\htmlData{" + orderedLiteral + "}{x}", "x", [ordered]),
        ("nested", #"\htmlData{p=50%}{\htmlData{q=20%}{x}}+y"#, "x+y", [p50, q20]),
        ("scoped-limits", #"{\scriptstyle\htmlData{p=1}{\sum\limits_i^n i}}+x"#,
            #"{\scriptstyle\sum\limits_i^n i}+x"#, [p1]),
        ("structured", #"\htmlData{p=1}{\sqrt[3]{\frac{\alpha}{x_i}}}"#,
            #"\sqrt[3]{\frac{\alpha}{x_i}}"#, [p1]),
        ("outside-comments", "\\htmlData %before\n{test=50%}%after\n{x+y}%outside-no-newline", "x+y", [test50])
    ]
    let evidence = try M12Contract.evidenceDirectory(cohort: "rawSource")
    var rawSourceCalls = 0, plainSourceCalls = 0, coreCalls = 0
    var ledger: [[String: Any]] = []
    func mathTokens(_ elements: [XMLElement]) -> [[String]] {
        elements.filter { ["mi", "mn", "mo"].contains($0.localName ?? "") }.map {
            [$0.localName ?? "", $0.stringValue ?? "", $0.sm02Attribute(forName: "data-atom-class")?.stringValue ?? "",
             $0.sm02Attribute(forName: "data-effective-atom-class")?.stringValue ?? "",
             $0.sm02Attribute(forName: "mathvariant")?.stringValue ?? ""]
        }
    }
    func spaces(_ elements: [XMLElement]) -> [String] {
        elements.filter { $0.localName == "mspace" && $0.sm02Attribute(forName: "data-tex-mu") != nil }.map {
            $0.sm02Attribute(forName: "data-tex-mu")?.stringValue ?? "<missing>"
        }
    }
    func mathScopes(_ elements: [XMLElement]) -> [[String]] {
        let names = ["mstyle", "msup", "msub", "msubsup", "munder", "mover", "munderover", "mfrac", "msqrt", "mroot"]
        return elements.filter { names.contains($0.localName ?? "") }.map {
            [$0.localName ?? "", $0.sm02Attribute(forName: "displaystyle")?.stringValue ?? "",
             $0.sm02Attribute(forName: "scriptlevel")?.stringValue ?? ""]
        }
    }
    for control in controls {
        for mode in [MathMode.inline, .display] {
            let stem = control.id + "." + mode.rawValue
            func request(_ text: String, suffix: String) throws -> CompileRequest {
                try .init(sources: .init(primary: .init(key: .init(documentID: "M12.rawSource." + control.id + suffix, revision: 1),
                    text: text, profile: RawDataContract.sourceProfile)), registry: registry.identity, mode: mode)
            }
            let input = try request(control.text, suffix: ".raw"), inputData = try InspectionEncoding.encode(input)
            try inputData.write(to: evidence.appendingPathComponent(stem + ".REQUEST.json"), options: .withoutOverwriting)
            try JSONSerialization.data(withJSONObject: ["id": control.id, "mode": mode.rawValue,
                "requestSHA256": M12Contract.sha(inputData), "nextStage": "rawSource",
                "policyRevision": CoreExporter.presentationRevision], options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".PREENTRY.json"), options: .withoutOverwriting)
            rawSourceCalls += 1
            let sourceOutcome = try compiler.compile(input), sourceData = try InspectionEncoding.encode(sourceOutcome)
            try sourceData.write(to: evidence.appendingPathComponent(stem + ".SOURCE.json"), options: .withoutOverwriting)
            guard case .compiled(let document) = sourceOutcome else {
                throw ContractError.invalid("Actual raw source control did not compile: " + stem)
            }
            #expect(document.draft.sources == input.sources && document.draft.registry == registry.identity)
            #expect(document.draft.producer == .compatibilityCompiler(revision: RawDataContract.compilerProducer))
            let owners = document.draft.nodes.filter { $0.rawDataAnnotation != nil }
            #expect(owners.count == control.metadata.count)
            let metadataData = try InspectionEncoding.encode(owners)
            try metadataData.write(to: evidence.appendingPathComponent(stem + ".METADATA.json"), options: .withoutOverwriting)
            for owner in owners {
                let record = try #require(owner.rawDataAnnotation)
                let declaration = try #require(control.metadata.first { $0.literal.utf8.elementsEqual(record.value.utf8) })
                #expect(record.attributes == declaration.attributes)
                let primary = document.draft.sources.primary
                let invocation = try primary.slice(record.invocation), argument = try primary.slice(record.rawArgument)
                let content = try primary.slice(record.rawContent)
                #expect(invocation.utf8.elementsEqual(RawDataCommand.htmlData.spelling.utf8))
                #expect(argument.utf8.elementsEqual(("{" + declaration.literal + "}").utf8))
                #expect(content.utf8.elementsEqual(declaration.literal.utf8))
                guard case .row(let children) = owner.kind else { throw ContractError.invalid("Actual raw body acquired a group barrier") }
                #expect(children.count == 1 && owner.origin.recipeID == RawDataContract.wrapperRecipeID)
            }
            coreCalls += 1
            let outcome = try emitter.export(document, target: .presentationW23)
            let presentationSHA = try M12Contract.save(outcome, to: evidence, name: stem + ".Presentation.json")
            let bundle = try M12Contract.exported(outcome)
            #expect(bundle.notation == document && bundle.coreSnapshot == .presentationW23)
            #expect(bundle.css == CoreFeatureCarriers.presentationCSS && bundle.stylesheetRevision == CoreExporter.presentationRevision)
            #expect(bundle.resourceDependencies.isEmpty)
            let xml = try XMLDocument(xmlString: bundle.markup), elements = M12Contract.xmlElementsPreorder(xml)
            let annotations = elements.filter {
                $0.localName == "annotation" && $0.sm02Attribute(forName: "encoding")?.stringValue == RawDataContract.annotationEncoding
            }
            #expect(annotations.count == owners.count)
            #expect(annotations.map { $0.sm02Attribute(forName: "data-owner-node")?.stringValue ?? "<missing>" } == owners.map { String($0.id.rawValue) })
            for (annotation, owner) in zip(annotations, owners) {
                let payload = try #require(annotation.stringValue)
                let record = try JSONDecoder().decode(RawDataAnnotation.self, from: Data(payload.utf8))
                #expect(record == owner.rawDataAnnotation)
                for attribute in record.attributes {
                    #expect(elements.allSatisfy { $0.sm02Attribute(forName: attribute.name) == nil })
                }
            }
            for node in document.draft.nodes {
                #expect(elements.filter { $0.sm02Attribute(forName: "data-node")?.stringValue == String(node.id.rawValue) }.count == 1)
            }
            #expect(elements.allSatisfy { !["script", "style", "img", "image", "svg", "iframe", "object"].contains($0.localName ?? "") })
            #expect(!bundle.css.contains("javascript:inert") && !bundle.css.contains("evil()"))
            let tex = elements.filter { $0.localName == "annotation" && $0.sm02Attribute(forName: "encoding")?.stringValue == "application/x-tex" }
            #expect(tex.count == 1 && tex.first?.stringValue?.utf8.elementsEqual(control.text.utf8) == true)
            let firstRecord = try #require(owners.first?.rawDataAnnotation)
            var oldHashes: [String: String] = [:]
            for (target, label) in [(CoreTarget.candidate2025, "LegacyTarget"), (.convergenceW19, "ConvergenceTarget")] {
                coreCalls += 1
                let old = try emitter.export(document, target: target)
                oldHashes[label] = try M12Contract.save(old, to: evidence, name: stem + "." + label + ".json")
                guard case .unsupported(let errors) = old else { throw ContractError.invalid("Old target silently dropped actual raw metadata") }
                #expect(errors.first?.code == .unsupportedFeature && errors.first?.featureID == "presentation-raw-data-literal")
                #expect(errors.first?.spans == [firstRecord.invocation, firstRecord.rawArgument, firstRecord.rawContent])
            }
            let plainRequest = try request(control.plain, suffix: ".plain")
            let plainRequestData = try InspectionEncoding.encode(plainRequest)
            try plainRequestData.write(to: evidence.appendingPathComponent(stem + ".Plain.REQUEST.json"), options: .withoutOverwriting)
            plainSourceCalls += 1
            let plainOutcome = try compiler.compile(plainRequest), plainData = try InspectionEncoding.encode(plainOutcome)
            try plainData.write(to: evidence.appendingPathComponent(stem + ".Plain.SOURCE.json"), options: .withoutOverwriting)
            guard case .compiled(let plainDocument) = plainOutcome else { throw ContractError.invalid("Actual plain transparency control did not compile: " + stem) }
            #expect(plainDocument.draft.nodes.allSatisfy { $0.rawDataAnnotation == nil })
            coreCalls += 1
            let plainCore = try emitter.export(plainDocument, target: .presentationW23)
            let plainSHA = try M12Contract.save(plainCore, to: evidence, name: stem + ".Plain.Presentation.json")
            let plain = try M12Contract.exported(plainCore)
            let plainElements = M12Contract.xmlElementsPreorder(try XMLDocument(xmlString: plain.markup))
            #expect(mathTokens(elements) == mathTokens(plainElements))
            #expect(spaces(elements) == spaces(plainElements))
            #expect(mathScopes(elements) == mathScopes(plainElements))
            let terminal: [String: Any] = ["id": control.id, "mode": mode.rawValue,
                "rawRequestSHA256": M12Contract.sha(inputData), "sourceOutcomeSHA256": M12Contract.sha(sourceData),
                "metadataSHA256": M12Contract.sha(metadataData), "presentationSHA256": presentationSHA,
                "oldTargetOutcomeSHA256": oldHashes, "plainRequestSHA256": M12Contract.sha(plainRequestData),
                "plainSourceOutcomeSHA256": M12Contract.sha(plainData), "plainPresentationSHA256": plainSHA,
                "rawOwnerOrder": owners.map { $0.id.rawValue }, "policyRevision": CoreExporter.presentationRevision,
                "CSSSHA256": M12Contract.sha(Data(bundle.css.utf8)), "frameworkAssertionsAreSeparate": true,
                "browser": "notRun", "native": "notRun", "mainPublicationAdmission": false]
            try JSONSerialization.data(withJSONObject: terminal, options: [.sortedKeys])
                .write(to: evidence.appendingPathComponent(stem + ".TERMINAL.json"), options: .withoutOverwriting)
            ledger.append(terminal)
        }
    }
    #expect(ledger.count == 20 && rawSourceCalls == 20 && plainSourceCalls == 20 && coreCalls == 80)
    try JSONSerialization.data(withJSONObject: ledger, options: [.sortedKeys])
        .write(to: evidence.appendingPathComponent("LEDGER.json"), options: .withoutOverwriting)
    let counts: [String: Any] = ["rawSourceCalls": rawSourceCalls, "plainSourceCalls": plainSourceCalls,
        "newSourceCalls": rawSourceCalls + plainSourceCalls, "CoreCalls": coreCalls, "rawLanes": ledger.count,
        "policyRevision": CoreExporter.presentationRevision, "evidenceDirectory": evidence.path,
        "browserRuns": 0, "nativeRuns": 0, "frameworkAssertionsAreSeparate": true]
    let data = try JSONSerialization.data(withJSONObject: counts, options: [.sortedKeys])
    try data.write(to: evidence.appendingPathComponent("COUNTS.json"), options: .withoutOverwriting)
    print("M12_REAL_RAW_SOURCE_CORE_METHOD_COUNTS=" + String(decoding: data, as: UTF8.self))
}
