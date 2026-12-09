// B-owned schema8 source/typed controls. No native/reference acceptance assertions.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathEngine
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

private enum FeatureSourceControl {
    static func request(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B15.feature.source", revision: 1),
            text: text, profile: .katex019)), registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ text: String, _ registry: RegistrySnapshot, mode: MathMode = .inline,
                        budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let outcome = try MathEngine(compiler: TeXCompiler(registry: registry)).compile(request(text, registry, mode: mode, budgets: budgets))
        guard case .completed(.compiled(let doc)) = outcome else { throw ContractError.invalid("Actual feature source rejected: \(text): \(outcome)") }
        #expect(doc.schemaVersion == 8 && doc.draft.atomContractRevision == FeatureContract.revision)
        let expectedProducer = registry.identity == (try RegistrySnapshot.featuresPrimaryDotlessIdentity)
            ? "W16.B.TeX.features-dotless.v1" : "W16.B.TeX.features.v1"
        #expect(doc.draft.producer == .compatibilityCompiler(revision: expectedProducer))
        #expect(doc.draft.registry == registry.identity && doc.draft.sources.primary.text == text)
        #expect(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(doc)) == doc)
        for node in doc.draft.nodes { try doc.draft.sources.validate(node.origin) }
        return doc
    }
    static func root(_ doc: ValidatedNotationDocument) throws -> NotationNode {
        try #require(doc.draft.nodes.first { $0.id == doc.draft.root })
    }
    static func text(_ spans: [SourceSpan], _ doc: ValidatedNotationDocument) -> [String] {
        let bytes = Array(doc.draft.sources.primary.text.utf8)
        return spans.map { String(decoding: bytes[$0.start..<$0.end], as: UTF8.self) }
    }
    static func reject(_ text: String, _ registry: RegistrySnapshot, code: Diagnostic.Code,
                       budgets: EngineBudgets = .init()) throws {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(request(text, registry, budgets: budgets)) else {
            Issue.record("Expected explicit feature rejection: \(text)"); return
        }
        #expect(errors.map(\.code) == [code])
        #expect(errors.allSatisfy { $0.backend == .source && !$0.spans.isEmpty })
    }
    static func export(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        let result = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        guard case .exported(let bundle) = result else { throw ContractError.invalid("Actual feature Core did not export: \(result)") }
        #expect(bundle.notation == doc && bundle.stylesheetRevision == "W16.B.Core.features.v1")
        #expect(bundle.css.isEmpty && bundle.resourceDependencies.isEmpty)
        #expect(bundle.diagnostics.contains { $0.code == .fidelityLoss && $0.severity == .warning && $0.backend == .core && $0.featureID == "core-features" && !$0.spans.isEmpty })
        let xml = try XMLDocument(xmlString: bundle.markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue == doc.draft.sources.primary.text)
        let linked = try xml.nodes(forXPath: "//*[@data-node]")
        #expect(linked.count == doc.draft.nodes.count)
        for node in doc.draft.nodes {
            let owners = try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']")
            #expect(owners.count == 1)
            let owner = try #require(owners.first as? XMLElement)
            let origin = try #require(owner.sm02Attribute(forName: "data-origin")?.stringValue)
            #expect(try JSONDecoder().decode(NotationOrigin.self, from: Data(origin.utf8)) == node.origin)
        }
        return bundle
    }
    static func manual(_ doc: ValidatedNotationDocument, nodes: [NotationNode]) throws -> ValidatedNotationDocument {
        try .init(.init(sources: doc.draft.sources, registry: doc.draft.registry, mode: doc.draft.mode,
            producer: .manualContractFixture(id: "B15.feature.adversarial"), root: doc.draft.root,
            nodes: nodes, atomContractRevision: doc.draft.atomContractRevision), budgets: doc.budgets)
    }
}

@Test func featuresPrimaryAllTwentyThreeCommandsLowerToClosedRealSourceOwnersInBothModes() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let decorations = DecorationKind.allCases.filter(\.isPrimary)
    let fractions = FeatureFractionCommand.allCases.filter(\.isPrimary)
    #expect(decorations.count == 18 && fractions.count == 5)
    for mode in [MathMode.inline, .display] {
        for kind in decorations {
            let source = kind.command + "{x}"
            let doc = try FeatureSourceControl.compile(source, registry, mode: mode)
            let root = try FeatureSourceControl.root(doc)
            guard case .group = root.kind else { Issue.record("Decoration did not own its base"); continue }
            #expect(root.decorationIntent?.kind == kind && root.generalizedFractionIntent == nil)
            #expect(root.origin.recipeID == FeatureContract.decorationRecipeID(kind))
            #expect(FeatureSourceControl.text(root.origin.spans, doc) == [source])
            #expect(doc.draft.nodes.filter { $0.decorationIntent != nil }.count == 1)
        }
        for command in fractions {
            let source = command.command + "{a}{b}"
            let doc = try FeatureSourceControl.compile(source, registry, mode: mode)
            let root = try FeatureSourceControl.root(doc)
            let intent = try #require(root.generalizedFractionIntent)
            guard case .fraction(let n, let d, let style, let bar) = root.kind else { Issue.record("Fraction changed containment kind"); continue }
            #expect(n != d && intent.command == command && style == intent.style.legacyStyle && bar == intent.thickness.hasBar)
            #expect(root.origin.recipeID == FeatureContract.fractionRecipeID(command))
            #expect(FeatureSourceControl.text(root.origin.spans, doc) == [source])
            #expect(intent.leftDelimiterID == ([.binom, .dbinom, .tbinom].contains(command) ? "(" : nil))
            #expect(intent.rightDelimiterID == ([.binom, .dbinom, .tbinom].contains(command) ? ")" : nil))
        }
    }
}

@Test func featuresNucleusRespectsActualFontStyleMclassAndNestedDecorationBarriers() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let controls: [(String, DecorationNucleus)] = [
        (#"\hat{x}_i"#, .character), (#"\hat{{x}}"#, .character), (#"\hat{\mathit{x}}"#, .character),
        (#"\hat{\boldsymbol{x}}"#, .composite), (#"\hat{\scriptstyle x}"#, .composite),
        (#"\hat{x+y}_i"#, .composite), (#"\hat{\hat{x}}"#, .composite), (#"\hat{}"#, .composite),
        (#"\hat{\imath}"#, .character), (#"\hat{𝑥}"#, .character)]
    for (source, expected) in controls {
        // Keep the original positive goal under its newly released explicit context;
        // the frozen primary selection's rejection is checked separately below.
        let selection = source == #"\hat{\imath}"# ? try RegistrySnapshot.featuresPrimaryDotless() : registry
        let doc = try FeatureSourceControl.compile(source, selection)
        let outer = try #require(doc.draft.nodes.last { $0.decorationIntent?.kind == .hat })
        #expect(outer.decorationIntent?.nucleus == expected)
    }
}

@Test func featuresWideSourceCardinalityUsesNormalizedOrdgroupItemsNotGlyphsOrTokens() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let controls: [(String, Int)] = [
        (#"\widehat{}"#, 0), (#"\widehat{x}"#, 1), (#"\widehat{xy}"#, 2),
        (#"\widehat{{xy}}"#, 2), (#"\widehat{{{xy}}}"#, 1), (#"\widehat{x^2+y}"#, 3),
        (#"\widehat{\mathit{xy}}"#, 1), (#"\widehat{\scriptstyle xy}"#, 1),
        (#"\widecheck{abcd}"#, 4), (#"\widetilde{abcdef}"#, 6)]
    for (source, count) in controls {
        let doc = try FeatureSourceControl.compile(source, registry)
        let intent = try #require(try FeatureSourceControl.root(doc).decorationIntent)
        #expect(intent.wideSourceItems == count)
        #expect(intent.wideVariant == (count <= 1 ? 1 : count <= 3 ? 2 : count <= 5 ? 3 : 4))
    }
}

@Test func featuresMixedBraceLabelsKeepUniqueLimitsThenOppositeSideOwnershipAndExactSpans() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    for above in [true, false] {
        let source = above ? #"\overbrace{a+b}_i^{n}"# : #"\underbrace{a+b}_{n}^i"#
        let doc = try FeatureSourceControl.compile(source, registry)
        let root = try FeatureSourceControl.root(doc)
        guard case .scripts(let labelled, let outerLower, let outerUpper, let outerPlacement) = root.kind else {
            Issue.record("Missing outer actual side-script owner"); continue
        }
        #expect(outerPlacement == .side && (above ? outerLower != nil && outerUpper == nil : outerLower == nil && outerUpper != nil))
        let inner = try #require(doc.draft.nodes.first { $0.id == labelled })
        guard case .scripts(let decoration, let innerLower, let innerUpper, let placement) = inner.kind else {
            Issue.record("Missing inner actual brace-label owner"); continue
        }
        #expect(placement == .limits && (above ? innerLower == nil && innerUpper != nil : innerLower != nil && innerUpper == nil))
        #expect(FeatureSourceControl.text(inner.origin.spans, doc) == (above ? [#"\overbrace{a+b}"#, #"^{n}"#] : [#"\underbrace{a+b}"#, #"_{n}"#]))
        #expect(FeatureSourceControl.text(root.origin.spans, doc) == [source])
        #expect(doc.draft.nodes.first { $0.id == decoration }?.decorationIntent?.kind == (above ? .overbrace : .underbrace))
        var parents: [NodeID: Int] = [:]
        for node in doc.draft.nodes { for child in node.kind.children { parents[child, default: 0] += 1 } }
        #expect(doc.draft.nodes.allSatisfy { $0.id == doc.draft.root ? parents[$0.id] == nil : parents[$0.id] == 1 })
    }
    let nested = try FeatureSourceControl.compile(#"\hat{\overbrace{x}^{n}}"#, registry)
    #expect(try FeatureSourceControl.root(nested).origin.spans.last?.end == nested.draft.sources.primary.text.utf8.count)
}

@Test func featuresArgumentEligibilityFuelAndFailedCallStateFollowFinitePrimaryRules() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    try FeatureSourceControl.reject(#"x^\hat{x}"#, registry, code: .invalidSyntax)
    try FeatureSourceControl.reject(#"\hat\frac12"#, registry, code: .invalidSyntax)
    _ = try FeatureSourceControl.compile(#"x^\dfrac12"#, registry)
    try FeatureSourceControl.reject(#"\hat{\hat{x}}"#, registry, code: .resourceExhausted, budgets: .init(expansionSteps: 1))
    let compiler = TeXCompiler(registry: registry)
    let request = try FeatureSourceControl.request(#"\widehat{x+y}_i"#, registry)
    let first = try InspectionEncoding.encode(compiler.compile(request))
    _ = try compiler.compile(FeatureSourceControl.request(#"\overbrace{x}^{a}^{b}"#, registry))
    #expect(try InspectionEncoding.encode(compiler.compile(request)) == first)
    try FeatureSourceControl.reject(#"x_1^2_3"#, registry, code: .invalidSyntax)
    try FeatureSourceControl.reject(#"\genfrac{}{}{0pt}{}{a}{b}"#, registry, code: .unsupportedFeature)
}

@Test func featuresOldContextsStayUnactivatedAndInheritedControlsKeepHistoricalProducers() throws {
    let old = try RegistrySnapshot.authoringStretch()
    #expect(TeXCompiler(registry: old).producerRevision == "W14.B.TeX.authoring.v2")
    for source in [#"\hat{x}"#, #"\widehat{x+y}"#, #"\overline{\frac ab}"#, #"\overbrace{a+b}^{n}"#, #"\dfrac ab"#, #"\binom nk"#] {
        try FeatureSourceControl.reject(source, old, code: .unsupportedFeature)
    }
    let registry = try RegistrySnapshot.featuresPrimary()
    _ = try FeatureSourceControl.compile(#"\overline{\frac{a}{b}}"#, registry)
    _ = try FeatureSourceControl.compile(#"\binom{n}{k}"#, registry, mode: .display)
    try FeatureSourceControl.reject(#"\text{a}"#, registry, code: .unsupportedFeature)
    try FeatureSourceControl.reject(#"\def\f{x}\f"#, registry, code: .unsupportedFeature)
}

@Test func featuresCoreAllPrimaryFormsExportLogicalOwnersWithoutPhysicalResourcesInBothModes() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let sources = DecorationKind.allCases.filter(\.isPrimary).map { $0.command + "{x}" }
        + FeatureFractionCommand.allCases.filter(\.isPrimary).map { $0.command + "{a}{b}" }
    #expect(sources.count == 23)
    for mode in [MathMode.inline, .display] {
        for source in sources {
            let doc = try FeatureSourceControl.compile(source, registry, mode: mode)
            _ = try FeatureSourceControl.export(doc, registry)
        }
    }
}

@Test func featuresCoreSixVerticalSlicesAndMixedBracesHaveValidExactCarrierAndLabelArity() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let sources = [#"\hat{x}_i"#, #"\widehat{x+y}"#, #"\overline{\frac{a}{b}}"#,
                   #"\overbrace{a+b}^{n}"#, #"\dfrac{a}{b}"#, #"\binom{n}{k}"#,
                   #"\overbrace{a+b}_i^{n}"#, #"\underbrace{a+b}_{n}^i"#, #"\vec{x}"#, #"\hat{x<y}"#]
    for source in sources {
        let bundle = try FeatureSourceControl.export(FeatureSourceControl.compile(source, registry), registry)
        let xml = try XMLDocument(xmlString: bundle.markup)
        for tag in ["mover", "munder", "msub", "msup", "mfrac"] {
            for element in try xml.nodes(forXPath: "//*[local-name()='\(tag)']") {
                #expect((element as? XMLElement)?.childCount == 2)
            }
        }
        if source == #"\hat{x}_i"# {
            #expect(try xml.nodes(forXPath: "//*[local-name()='mover' and @accent='true']/*[local-name()='mo']").first?.stringValue == "^")
        }
        if source == #"\vec{x}"# {
            #expect(try xml.nodes(forXPath: "//*[local-name()='mover']/*[local-name()='mo' and @stretchy='false']").first?.stringValue == "\u{20d7}")
        }
        if source == #"\binom{n}{k}"# {
            #expect(try xml.nodes(forXPath: "//*[local-name()='mfrac' and @linethickness='0']").count == 1)
            #expect(try xml.nodes(forXPath: "//*[@fence='true']").map(\.stringValue) == ["(", ")"])
        }
        if source == #"\overbrace{a+b}_i^{n}"# {
            #expect(try xml.nodes(forXPath: "//*[local-name()='msub']/*[local-name()='mover' and @accent='false']").count == 1)
        }
        if source == #"\underbrace{a+b}_{n}^i"# {
            #expect(try xml.nodes(forXPath: "//*[local-name()='msup']/*[local-name()='munder' and @accentunder='false']").count == 1)
        }
    }
}

@Test func featuresCoreChargesAnonymousCarriersAndFractionFencesBeforeReturningAnyBundle() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let limited = try FeatureSourceControl.compile(#"\hat{x}"#, registry, budgets: .init(drawOperations: 5))
    guard case .failed(let diagnostics) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(limited, target: .candidate2025) else {
        Issue.record("Anonymous carrier escaped the element budget"); return
    }
    #expect(diagnostics.map(\.code) == [.resourceExhausted])
    let exact = try FeatureSourceControl.compile(#"\hat{x}"#, registry, budgets: .init(drawOperations: 6))
    _ = try FeatureSourceControl.export(exact, registry)
    let fraction = try FeatureSourceControl.compile(#"\binom nk"#, registry, budgets: .init(drawOperations: 9))
    guard case .failed(let diagnostics) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(fraction, target: .candidate2025) else {
        Issue.record("Anonymous binomial wrappers escaped the element budget"); return
    }
    #expect(diagnostics.map(\.code) == [.resourceExhausted])
}

@Test func featuresCoreKeepsWrongBindingsAndInheritedAuthoringExclusionsDistinct() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let doc = try FeatureSourceControl.compile(#"\widehat{x+y}"#, registry)
    for exporter in [CoreExporter(registry: registry), CoreExporter(registry: try .authoringStretch(), middleSpacing: .classlessMiddle)] {
        guard case .unsupported(let diagnostics) = try exporter.export(doc, target: .candidate2025) else {
            Issue.record("Feature Core accepted an unqualified policy/registry"); continue
        }
        #expect(diagnostics.map(\.code) == [.resourceMismatch])
    }
    for source in [#"a\!b"#, #"\begin{matrix}a\\[0pt]b\end{matrix}"#, #"\begin{matrix}\hline a\end{matrix}"#] {
        let sourceDoc = try FeatureSourceControl.compile(source, registry)
        guard case .unsupported(let diagnostics) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(sourceDoc, target: .candidate2025) else {
            Issue.record("Primary feature target silently widened authored options"); continue
        }
        #expect(diagnostics.map(\.code) == [.unsupportedFeature] && diagnostics.allSatisfy { !$0.spans.isEmpty })
    }
}

@Test func featuresCoreRejectsValidStretchIntentAndUnnormalizedMixedBraceOwnership() throws {
    let stretch = try RegistrySnapshot.featuresStretch()
    let original = try FeatureSourceControl.compile(#"\hat{x}"#, stretch)
    let root = try FeatureSourceControl.root(original)
    let unsupported = NotationNode(id: root.id, kind: root.kind,
        origin: .init(spans: root.origin.spans, recipeID: FeatureContract.decorationRecipeID(.overrightarrow)),
        decorationIntent: .init(kind: .overrightarrow, nucleus: .character))
    let typed = try FeatureSourceControl.manual(original, nodes: original.draft.nodes.map { $0.id == root.id ? unsupported : $0 })
    guard case .unsupported(let errors) = try CoreExporter(registry: stretch, middleSpacing: .classlessMiddle).export(typed, target: .candidate2025) else {
        Issue.record("An unimplemented typed stretch decoration acquired a Core bundle"); return
    }
    #expect(errors.map(\.code) == [.unsupportedFeature] && errors.first?.spans == unsupported.origin.spans)

    let registry = try RegistrySnapshot.featuresPrimary()
    let mixed = try FeatureSourceControl.compile(#"\overbrace{x}_i^n"#, registry)
    let outer = try FeatureSourceControl.root(mixed)
    guard case .scripts(let innerID, let lower, _, _) = outer.kind,
          let inner = mixed.draft.nodes.first(where: { $0.id == innerID }),
          case .scripts(let base, _, let upper, _) = inner.kind else {
        Issue.record("Mixed control lost its distinct source owners"); return
    }
    let raw = NotationNode(id: outer.id, kind: .scripts(base: base, lower: lower, upper: upper, placement: .side), origin: outer.origin)
    let rawDoc = try FeatureSourceControl.manual(mixed, nodes: mixed.draft.nodes.filter { $0.id != innerID }.map { $0.id == outer.id ? raw : $0 })
    guard case .unsupported(let mixedErrors) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(rawDoc, target: .candidate2025) else {
        Issue.record("Raw mixed label/side intent was silently reassociated by Core"); return
    }
    #expect(mixedErrors.map(\.code) == [.unsupportedFeature] && mixedErrors.first?.spans == outer.origin.spans)
}

@Test func featuresTypedNucleusAndOwnershipGuardsKeepWarningsBoundToActualFeatureSpans() throws {
    let registry = try RegistrySnapshot.featuresPrimary()
    let doc = try FeatureSourceControl.compile(#"\hat{x}"#, registry)
    let root = try FeatureSourceControl.root(doc)
    let forged = NotationNode(id: root.id, kind: root.kind, origin: root.origin,
        decorationIntent: .init(kind: .hat, nucleus: .composite))
    #expect(throws: ContractError.self) {
        try FeatureSourceControl.manual(doc, nodes: doc.draft.nodes.map { $0.id == root.id ? forged : $0 })
    }
    guard case .group(let base) = root.kind else { Issue.record("Missing decoration base"); return }
    let shared = NotationNode(id: root.id, kind: .row([base, base]), origin: root.origin)
    #expect(throws: ContractError.self) {
        try FeatureSourceControl.manual(doc, nodes: doc.draft.nodes.map { $0.id == root.id ? shared : $0 })
    }
    let nested = try FeatureSourceControl.compile(#"\hat{\overline{x}}"#, registry)
    let bundle = try FeatureSourceControl.export(nested, registry)
    let warning = try #require(bundle.diagnostics.first { $0.featureID == "core-features" })
    #expect(warning.spans == nested.draft.nodes.filter { $0.decorationIntent != nil }.flatMap(\.origin.spans))
    let bare = try FeatureSourceControl.compile("x", registry)
    guard case .exported(let bareBundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(bare, target: .candidate2025) else {
        Issue.record("Bare inherited atom failed the new context"); return
    }
    #expect(!bareBundle.diagnostics.contains { $0.featureID == "core-features" })
}

@Test func featuresDotlessTypedAliasesRetainExactPinLogicalTextAndTargetFontRecipes() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let commands = try #require(registry.manifest.fontStyle).commands.map(\.spelling)
    for mode in [MathMode.inline, .display] {
        for name in PinnedBuiltinDefinition.featureDotlessNames {
            let definition = try PinnedBuiltinDefinition(macroName: name)
            let logical = try #require(definition.coreText)
            for wrapper in [String?.none] + commands.map(Optional.some) {
                func source(_ atom: String) -> String {
                    let accent = #"\hat{"# + atom + "}"
                    return wrapper.map { $0 + "{" + accent + "}" } ?? accent
                }
                let doc = try FeatureSourceControl.compile(source(name), registry, mode: mode)
                let atom = try #require(doc.draft.nodes.first { $0.origin.expansions.contains { $0.pinnedDefinition == definition } })
                let expansion = try #require(atom.origin.expansions.first { $0.pinnedDefinition == definition })
                #expect(try doc.draft.sources.primary.slice(expansion.invocation) == name)
                #expect(expansion.definition == nil && definition.recipe == .dualOutputDotless)
                #expect(definition.replacement.text == #"\html@mathml{"# + definition.target + "}{" + logical + "}")
                let target = try FeatureSourceControl.compile(source(definition.target), registry, mode: mode)
                let targetAtom = try #require(target.draft.nodes.first { if case .atom(let text, _, _, _) = $0.kind { text == definition.text } else { false } })
                #expect(atom.kind == targetAtom.kind && atom.fontRecipe == targetAtom.fontRecipe)
                #expect(atom.compatibilityFace == targetAtom.compatibilityFace && atom.coreText == targetAtom.coreText)
                if let recipe = atom.fontRecipe {
                    #expect(recipe.physicalText == definition.text && recipe.logicalText == logical)
                } else {
                    #expect(atom.compatibilityFace == .mathItalic && atom.coreText == logical)
                }
                let bundle = try FeatureSourceControl.export(doc, registry)
                let xml = try XMLDocument(xmlString: bundle.markup)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mi']").contains { $0.stringValue == logical })
                // Exact provenance retains the physical tuple; visible tokens use its logical branch.
                let tokens = try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo' or local-name()='mn']")
                #expect(tokens.allSatisfy { !($0.stringValue ?? "").contains(definition.text) })
            }
        }
    }
}

@Test func featuresDotlessExactContextCombinedFuelDefinitionBytesAndFailedCallState() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    #expect(TeXCompiler(registry: registry).producerRevision == "W16.B.TeX.features-dotless.v1")
    for name in PinnedBuiltinDefinition.featureDotlessNames {
        for mode in [MathMode.inline, .display] {
            let bare = try FeatureSourceControl.compile(name, registry, mode: mode, budgets: .init(expansionSteps: 1))
            guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(bare, target: .candidate2025) else {
                Issue.record("Bare finite dotless alias did not export"); continue
            }
            #expect(bundle.notation == bare && !bundle.diagnostics.contains { $0.featureID == "core-features" })
            let logical = try #require(try PinnedBuiltinDefinition(macroName: name).coreText)
            let xml = try XMLDocument(xmlString: bundle.markup)
            #expect(try xml.nodes(forXPath: "//*[local-name()='mi']").first?.stringValue == logical)
        }
    }
    for old in [try RegistrySnapshot.featuresPrimary(), try RegistrySnapshot.featuresStretch()] {
        #expect(TeXCompiler(registry: old).producerRevision == "W16.B.TeX.features.v1")
        for name in PinnedBuiltinDefinition.featureDotlessNames {
            try FeatureSourceControl.reject(#"\hat{"# + name + "}", old, code: .unsupportedFeature)
        }
    }
    let text = #"\hat{\imath }"#
    let definition = try PinnedBuiltinDefinition(macroName: #"\imath"#)
    let exactBytes = text.utf8.count + definition.replacement.text.utf8.count
    let exact = try FeatureSourceControl.compile(text, registry, budgets: .init(sourceBytes: exactBytes, expansionSteps: 2))
    let invocation = try #require(exact.draft.nodes.flatMap(\.origin.expansions).first?.invocation)
    #expect(try exact.draft.sources.primary.slice(invocation) == #"\imath"#)
    try FeatureSourceControl.reject(text, registry, code: .resourceExhausted, budgets: .init(sourceBytes: exactBytes - 1, expansionSteps: 2))
    try FeatureSourceControl.reject(text, registry, code: .resourceExhausted, budgets: .init(expansionSteps: 1))
    try FeatureSourceControl.reject(#"\hat{\Imath}"#, registry, code: .unsupportedFeature)
    let compiler = TeXCompiler(registry: registry)
    let request = try FeatureSourceControl.request(text, registry)
    let first = try InspectionEncoding.encode(compiler.compile(request))
    _ = try compiler.compile(FeatureSourceControl.request(#"\hat{\imath}^{a}^{b}"#, registry))
    #expect(try InspectionEncoding.encode(compiler.compile(request)) == first)
}

@Test func featuresDotlessCoreRejectsOldRegistryProvenanceAndUnqualifiedPolicy() throws {
    let registry = try RegistrySnapshot.featuresPrimaryDotless()
    let doc = try FeatureSourceControl.compile(#"\hat{\jmath}"#, registry)
    _ = try FeatureSourceControl.export(doc, registry)
    guard case .unsupported(let policyErrors) = try CoreExporter(registry: registry).export(doc, target: .candidate2025) else {
        Issue.record("Dotless selection lost its explicit Core policy guard"); return
    }
    #expect(policyErrors.map(\.code) == [.resourceMismatch])
    let old = try RegistrySnapshot.featuresPrimary()
    let oldBinding = try ValidatedNotationDocument(.init(sources: doc.draft.sources, registry: old.identity,
        mode: doc.draft.mode, producer: .manualContractFixture(id: "B15.dotless-old-registry"),
        root: doc.draft.root, nodes: doc.draft.nodes, atomContractRevision: FeatureContract.revision))
    guard case .unsupported(let errors) = try CoreExporter(registry: old, middleSpacing: .classlessMiddle).export(oldBinding, target: .candidate2025) else {
        Issue.record("New dual-output provenance widened frozen primary Core"); return
    }
    #expect(errors.map(\.code) == [.resourceMismatch] && errors.allSatisfy { !$0.spans.isEmpty })
}
