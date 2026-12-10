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
    static let xpath = "//*[local-name()='annotation'][@encoding='application/vnd.rhoe.raw-data+json;version=1']"
}




