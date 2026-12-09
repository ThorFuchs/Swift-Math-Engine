import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathNotation
import SwiftMathMathML

private enum KFraction {
    static func request(_ source: String, _ registry: RegistrySnapshot, mode: MathMode = .display, budgets: EngineBudgets = .init()) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B17.fraction-source", revision: 1), text: source, profile: .katex019)),
            registry: registry.identity, mode: mode, budgets: budgets)
    }
    static func compile(_ source: String, _ registry: RegistrySnapshot, mode: MathMode = .display) throws -> ValidatedNotationDocument {
        guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(request(source, registry, mode: mode)) else {
            throw ContractError.invalid("Expected actual selected fraction source: " + source)
        }
        let producer = registry.identity == (try RegistrySnapshot.featuresDisplayDotlessV2Identity)
            ? "W18.B.TeX.features-display.v2" : "W18.B.TeX.features-stretch.v2"
        #expect(doc.draft.producer == .compatibilityCompiler(revision: producer))
        return doc
    }
    static func owner(_ doc: ValidatedNotationDocument, _ command: FeatureFractionCommand) throws -> NotationNode {
        try #require(doc.draft.nodes.first { $0.generalizedFractionIntent?.command == command })
    }
    static func core(_ doc: ValidatedNotationDocument, _ registry: RegistrySnapshot) throws -> CoreExportBundle {
        guard case .exported(let bundle) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
            throw ContractError.invalid("Expected finite generalized fraction Core")
        }
        #expect(bundle.notation == doc && bundle.resourceDependencies.isEmpty && bundle.css.isEmpty)
        #expect(bundle.stylesheetRevision == (registry.identity == (try RegistrySnapshot.featuresDisplayDotlessV2Identity)
            ? "W18.B.Core.features-display.v2" : "W18.B.Core.features-stretch.v2"))
        let xml = try XMLDocument(xmlString: bundle.markup)
        for node in doc.draft.nodes { #expect(try xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").count == 1) }
        return bundle
    }
    static func atoms(_ id: NodeID, _ doc: ValidatedNotationDocument) -> String {
        let nodes = Dictionary(uniqueKeysWithValues: doc.draft.nodes.map { ($0.id, $0) })
        var stack = [id], text = ""
        while let id = stack.popLast(), let node = nodes[id] {
            if case .atom(let value, _, _, _) = node.kind { text += node.coreText ?? value }
            else { stack += node.kind.children.reversed() }
        }
        return text
    }
    static func forged(_ doc: ValidatedNotationDocument, node: NotationNode,
                       intent: GeneralizedFractionIntent, registry: RegistryIdentity? = nil) throws -> ValidatedNotationDocument {
        let replacement = NotationNode(id: node.id, kind: node.kind, origin: node.origin, generalizedFractionIntent: intent)
        return try .init(.init(sources: doc.draft.sources, registry: registry ?? doc.draft.registry, mode: doc.draft.mode,
            producer: .manualContractFixture(id: "B17.provenance-forgery"), root: doc.draft.root,
            nodes: doc.draft.nodes.map { $0.id == node.id ? replacement : $0 }, atomContractRevision: FeatureContract.revision), budgets: doc.budgets)
    }
}

@Test func k1AllEightFractionCommandsHaveRealOrderedRoleProvenanceAndCore() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    let cases: [(String, FeatureFractionCommand)] = [
        (#"\cfrac{a}{b}"#, .cfrac), (#"\genfrac{(}{)}{.2pt}{2}{a}{b}"#, .genfrac),
        (#"{a\over b}"#, .over), (#"{a\choose b}"#, .choose), (#"{a\atop b}"#, .atop),
        (#"{a\brace b}"#, .brace), (#"{a\brack b}"#, .brack), (#"{a\above{}b}"#, .above)
    ]
    for (source, command) in cases {
        let doc = try KFraction.compile(source, registry), node = try KFraction.owner(doc, command)
        let intent = try #require(node.generalizedFractionIntent), provenance = try #require(intent.provenance)
        #expect(try doc.draft.sources.primary.slice(provenance.command) == command.command)
        let roles: [FractionArgumentRole] = command == .genfrac ? [.leftDelimiter, .rightDelimiter, .thickness, .style, .numerator, .denominator]
            : command == .above ? [.thickness, .numerator, .denominator] : [.numerator, .denominator]
        #expect(provenance.arguments.map(\.role) == roles)
        for argument in provenance.arguments {
            try doc.draft.sources.validate(argument.origin)
            #expect(argument.origin.spans.allSatisfy { $0.start >= provenance.scope.start && $0.end <= provenance.scope.end })
        }
        let bundle = try KFraction.core(doc, registry), xml = try XMLDocument(xmlString: bundle.markup)
        let marker = try #require(xml.nodes(forXPath: "//*[@data-node='\(node.id.rawValue)']").first as? XMLElement)
        #expect(marker.sm02Attribute(forName: "data-fraction-command")?.stringValue == command.command)
        if command == .cfrac { #expect(bundle.diagnostics.contains { $0.featureID == "core-continued-fraction-strut" && $0.code == .fidelityLoss }) }
    }
    for old in [try RegistrySnapshot.featuresPrimary(), try .featuresPrimaryDotless(), try .featuresStretch()] {
        for (source, _) in cases {
            guard case .rejected(let errors) = try TeXCompiler(registry: old).compile(KFraction.request(source, old)) else {
                Issue.record("Old selectors cannot acquire the eight selected commands"); continue
            }
            #expect(errors.first?.code == .unsupportedFeature)
        }
    }
}

@Test func k1InfixCurrentGroupAndStyleRemainderBindWithoutLostChildren() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    let doc = try KFraction.compile(#"a+b\over c+d"#, registry), node = try KFraction.owner(doc, .over)
    guard case .fraction(let numerator, let denominator, _, _) = node.kind else { Issue.record("Missing fraction"); return }
    #expect(KFraction.atoms(numerator, doc) == "a+b" && KFraction.atoms(denominator, doc) == "c+d")
    let styled = try KFraction.compile(#"\displaystyle a\over b"#, registry)
    let root = try #require(styled.draft.nodes.first { $0.id == styled.draft.root })
    #expect(root.generalizedFractionIntent?.command == .over && root.mathStyle == nil)
    let nested = try KFraction.compile(#"{a\over b}+{c\atop d}"#, registry)
    #expect(nested.draft.nodes.filter { $0.generalizedFractionIntent != nil }.count == 2)
    _ = try KFraction.core(nested, registry)
    for source in [#"a\over b\over c"#, #"a\above1pt b\atop c"#, #"x^\over"#] {
        guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(KFraction.request(source, registry)) else {
            Issue.record("Invalid current-group infix syntax must reject"); continue
        }
        #expect(errors.first?.code == .invalidSyntax && !(errors.first?.spans.isEmpty ?? true))
    }
    for source in [#"\over"#, #"\over b"#, #"a\over"#, #"x^{a\over b}"#, #"x^\cfrac{a}{b}"#] {
        _ = try KFraction.core(KFraction.compile(source, registry), registry)
    }
    let unicode = try KFraction.compile(#"α\over β"#, registry)
    let original = try #require(try KFraction.owner(unicode, .over).generalizedFractionIntent?.provenance)
    #expect(original.command.start == "α".utf8.count)
    let continued = try KFraction.compile(#"\cfrac[l]{a}{b}"#, registry)
    let cfrac = try KFraction.owner(continued, .cfrac)
    if case .fraction(let numerator, let denominator, _, _) = cfrac.kind {
        #expect(KFraction.atoms(numerator, continued) == "[" && KFraction.atoms(denominator, continued) == "l")
    } else { Issue.record("No optional cfrac alignment syntax is activated") }
}

@Test func k1GenfracBlankExplicitSignedStylesAndIgnoredArgumentsRemainDistinct() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2()
    for (raw, expected) in [("", FeatureFractionStyle.inherited), ("0", .display), ("1", .text), ("2", .script),
                            ("3", .scriptScript), ("9", .inherited), ("12", .text), ("abc", .inherited)] {
        let source = #"\genfrac{}{}{}{"# + raw + "}{a}{b}"
        let doc = try KFraction.compile(source, registry), owner = try KFraction.owner(doc, .genfrac)
        #expect(owner.generalizedFractionIntent?.style == expected)
        #expect(owner.generalizedFractionIntent?.thickness == .defaultRule)
        _ = try KFraction.core(doc, registry)
    }
    for size in ["0pt", "-0pt", "-.2em"] {
        let doc = try KFraction.compile(#"\genfrac{}{}{"# + size + "}{}{a}{b}", registry)
        let owner = try KFraction.owner(doc, .genfrac), fraction = try #require(owner.generalizedFractionIntent)
        #expect(!fraction.thickness.hasBar && fraction.thicknessOrigin != nil)
        #expect(try doc.draft.sources.primary.slice(fraction.thicknessOrigin!.spans[0]) == "{" + size + "}")
        let xml = try XMLDocument(xmlString: KFraction.core(doc, registry).markup)
        #expect(try xml.nodes(forXPath: "//*[local-name()='mfrac' and @linethickness='0']").count == 1)
    }
    let ignored = try KFraction.compile(#"\genfrac{x}{y}{}{}{a}{b}"#, registry)
    let fraction = try #require(try KFraction.owner(ignored, .genfrac).generalizedFractionIntent)
    #expect(fraction.leftDelimiterID == nil && fraction.rightDelimiterID == nil)
    #expect(ignored.draft.nodes.filter { if case .atom = $0.kind { true } else { false } }.count == 2)
    #expect(try ignored.draft.sources.primary.slice(fraction.provenance!.arguments[0].origin.spans[0]) == "{x}")
    let nestedDelimiter = try KFraction.compile(#"\genfrac{{(}}{)}{}{}{a}{b}"#, registry)
    #expect(try KFraction.owner(nestedDelimiter, .genfrac).generalizedFractionIntent?.leftDelimiterID == nil)
    for unit in FeatureLengthUnit.allCases {
        let doc = try KFraction.compile(#"\genfrac{}{}{1"# + unit.rawValue + "}{}{a}{b}", registry)
        let outcome = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025)
        if [.em, .ex, .pt, .mm, .cm, .in, .px, .pc].contains(unit) {
            guard case .exported = outcome else { Issue.record("Reviewed positive logical unit must export"); continue }
        } else {
            guard case .unsupported(let diagnostics) = outcome else { Issue.record("Unreviewed positive conversion must stay Core unsupported"); continue }
            #expect(diagnostics.first?.code == .unsupportedFeature)
        }
    }
}

@Test func k1FractionProvenanceForgeriesAndDiscardedWorkFailBeforePublication() throws {
    let registry = try RegistrySnapshot.featuresStretchDotlessV2(), source = #"z+\genfrac{x}{y}{}{}{a}{b}"#
    let doc = try KFraction.compile(source, registry), node = try KFraction.owner(doc, .genfrac)
    let fraction = try #require(node.generalizedFractionIntent), provenance = try #require(fraction.provenance)
    let noProvenance = GeneralizedFractionIntent(command: fraction.command, style: fraction.style, thickness: fraction.thickness)
    #expect(throws: ContractError.self) { try KFraction.forged(doc, node: node, intent: noProvenance) }
    #expect(throws: ContractError.self) {
        try FractionSourceProvenance(command: provenance.command, scope: provenance.scope, arguments: Array(provenance.arguments.reversed()))
    }
    var outside = provenance.arguments
    outside[0] = .init(role: .leftDelimiter, origin: try .init(spans: [doc.draft.sources.primary.span(0..<1)]))
    let wrong = try FractionSourceProvenance(command: provenance.command, scope: provenance.scope, arguments: outside)
    let changed = GeneralizedFractionIntent(command: .genfrac, style: fraction.style, thickness: fraction.thickness, provenance: wrong)
    #expect(throws: ContractError.self) { try KFraction.forged(doc, node: node, intent: changed) }
    #expect(throws: ContractError.self) { try KFraction.forged(doc, node: node, intent: fraction, registry: RegistrySnapshot.featuresStretchIdentity) }
    let small = #"\genfrac{x}{y}{}{}{a}{b}"#, actual = try KFraction.compile(small, registry)
    let compiler = TeXCompiler(registry: registry)
    guard case .rejected(let errors) = try compiler.compile(
        KFraction.request(small, registry, budgets: .init(nodes: actual.draft.nodes.count))) else {
        Issue.record("Ignored argument nodes must not refund total allocation work"); return
    }
    #expect(errors.first?.code == .resourceExhausted)
    guard case .compiled(let fresh) = try compiler.compile(KFraction.request(small, registry)) else {
        Issue.record("A failed temporary-argument call must not poison the next call"); return
    }
    #expect(try InspectionEncoding.encode(fresh) == InspectionEncoding.encode(actual))
}


// Independent A106 source-role vectors from a32cb8e022279de1054b7213f0aaf88583010685,
// Specs/A17/K101/genfrac-role-expectations.json. No glyph/argument-side inference.
private let a17GenfracRoles: [(input: String, side: String, id: String?, logical: String?)] = [
    ("(", "left", "(", "("),
    ("(", "right", nil, nil),
    ("\\lparen", "left", "\\lparen", "("),
    ("\\lparen", "right", nil, nil),
    (")", "left", nil, nil),
    (")", "right", ")", ")"),
    ("\\rparen", "left", nil, nil),
    ("\\rparen", "right", "\\rparen", ")"),
    ("[", "left", "[", "["),
    ("[", "right", nil, nil),
    ("\\lbrack", "left", "\\lbrack", "["),
    ("\\lbrack", "right", nil, nil),
    ("]", "left", nil, nil),
    ("]", "right", "]", "]"),
    ("\\rbrack", "left", nil, nil),
    ("\\rbrack", "right", "\\rbrack", "]"),
    ("\\{", "left", "\\{", "{"),
    ("\\{", "right", nil, nil),
    ("\\lbrace", "left", "\\lbrace", "{"),
    ("\\lbrace", "right", nil, nil),
    ("\\}", "left", nil, nil),
    ("\\}", "right", "\\}", "}"),
    ("\\rbrace", "left", nil, nil),
    ("\\rbrace", "right", "\\rbrace", "}"),
    ("\\lfloor", "left", "\\lfloor", "⌊"),
    ("\\lfloor", "right", nil, nil),
    ("\\rfloor", "left", nil, nil),
    ("\\rfloor", "right", "\\rfloor", "⌋"),
    ("⌊", "left", "⌊", "⌊"),
    ("⌊", "right", nil, nil),
    ("⌋", "left", nil, nil),
    ("⌋", "right", "⌋", "⌋"),
    ("\\lceil", "left", "\\lceil", "⌈"),
    ("\\lceil", "right", nil, nil),
    ("\\rceil", "left", nil, nil),
    ("\\rceil", "right", "\\rceil", "⌉"),
    ("⌈", "left", "⌈", "⌈"),
    ("⌈", "right", nil, nil),
    ("⌉", "left", nil, nil),
    ("⌉", "right", "⌉", "⌉"),
    ("<", "left", nil, nil),
    ("<", "right", nil, nil),
    (">", "left", nil, nil),
    (">", "right", nil, nil),
    ("\\langle", "left", "\\langle", "⟨"),
    ("\\langle", "right", nil, nil),
    ("⟨", "left", "⟨", "⟨"),
    ("⟨", "right", nil, nil),
    ("\\rangle", "left", nil, nil),
    ("\\rangle", "right", "\\rangle", "⟩"),
    ("⟩", "left", nil, nil),
    ("⟩", "right", "⟩", "⟩"),
    ("\\lt", "left", nil, nil),
    ("\\lt", "right", nil, nil),
    ("\\gt", "left", nil, nil),
    ("\\gt", "right", nil, nil),
    ("\\lvert", "left", "\\lvert", "∣"),
    ("\\lvert", "right", nil, nil),
    ("\\rvert", "left", nil, nil),
    ("\\rvert", "right", "\\rvert", "∣"),
    ("\\lVert", "left", "\\lVert", "∥"),
    ("\\lVert", "right", nil, nil),
    ("\\rVert", "left", nil, nil),
    ("\\rVert", "right", "\\rVert", "∥"),
    ("\\lgroup", "left", "\\lgroup", "⟮"),
    ("\\lgroup", "right", nil, nil),
    ("\\rgroup", "left", nil, nil),
    ("\\rgroup", "right", "\\rgroup", "⟯"),
    ("⟮", "left", "⟮", "⟮"),
    ("⟮", "right", nil, nil),
    ("⟯", "left", nil, nil),
    ("⟯", "right", "⟯", "⟯"),
    ("\\lmoustache", "left", "\\lmoustache", "⎰"),
    ("\\lmoustache", "right", nil, nil),
    ("\\rmoustache", "left", nil, nil),
    ("\\rmoustache", "right", "\\rmoustache", "⎱"),
    ("⎰", "left", "⎰", "⎰"),
    ("⎰", "right", nil, nil),
    ("⎱", "left", nil, nil),
    ("⎱", "right", "⎱", "⎱"),
    ("/", "left", nil, nil),
    ("/", "right", nil, nil),
    ("\\backslash", "left", nil, nil),
    ("\\backslash", "right", nil, nil),
    ("|", "left", nil, nil),
    ("|", "right", nil, nil),
    ("\\vert", "left", nil, nil),
    ("\\vert", "right", nil, nil),
    ("\\|", "left", nil, nil),
    ("\\|", "right", nil, nil),
    ("\\Vert", "left", nil, nil),
    ("\\Vert", "right", nil, nil),
    ("\\uparrow", "left", nil, nil),
    ("\\uparrow", "right", nil, nil),
    ("\\Uparrow", "left", nil, nil),
    ("\\Uparrow", "right", nil, nil),
    ("\\downarrow", "left", nil, nil),
    ("\\downarrow", "right", nil, nil),
    ("\\Downarrow", "left", nil, nil),
    ("\\Downarrow", "right", nil, nil),
    ("\\updownarrow", "left", nil, nil),
    ("\\updownarrow", "right", nil, nil),
    ("\\Updownarrow", "left", nil, nil),
    ("\\Updownarrow", "right", nil, nil),
    (".", "left", nil, nil),
    (".", "right", nil, nil)
]

@Test func k1V2AllAuthoritativeDelimiterRolesPreserveLogicalSidesAndOriginalArguments() throws {
    #expect(a17GenfracRoles.count == 106)
    #expect(a17GenfracRoles.filter { $0.id != nil }.count == 36)
    for registry in [try RegistrySnapshot.featuresStretchDotlessV2(), try .featuresDisplayDotlessV2()] {
        for mode in [MathMode.inline, .display] {
            for role in a17GenfracRoles {
                let left = role.side == "left" ? role.input : ""
                let right = role.side == "right" ? role.input : ""
                let text = #"\genfrac{"# + left + "}{" + right + "}{}{}{a}{b}"
                let doc = try KFraction.compile(text, registry, mode: mode)
                let owner = try KFraction.owner(doc, .genfrac), f = try #require(owner.generalizedFractionIntent)
                #expect(f.leftDelimiterID == (role.side == "left" ? role.id : nil))
                #expect(f.rightDelimiterID == (role.side == "right" ? role.id : nil))
                let provenance = try #require(f.provenance)
                #expect(try doc.draft.sources.primary.slice(provenance.arguments[0].origin.spans[0]) == "{" + left + "}")
                #expect(try doc.draft.sources.primary.slice(provenance.arguments[1].origin.spans[0]) == "{" + right + "}")
                let core = try KFraction.core(doc, registry), xml = try XMLDocument(xmlString: core.markup)
                let fences = try xml.nodes(forXPath: "//*[local-name()='mo' and @fence='true']").compactMap(\.stringValue)
                #expect(fences == (role.logical.map { [$0] } ?? []))
            }
        }
    }
}

@Test func k1V2VerifiedPlainRecipesRetainParenthesesButNotAuthoredWrappers() throws {
    let positives: [(String, String?, String?)] = [
        (#"\genfrac{(}{)}{1pt}{0}{a}{b}"#, "(", ")"),
        (#"\genfrac{(}{}{}{}{a}{b}"#, "(", nil),
        (#"\genfrac{}{)}{}{}{a}{b}"#, nil, ")")
    ]
    let ignored: [(String, String)] = [
        (")", "("), ("(x", ")y"), ("{(}", "{)}"),
        (#"\mathrm{(}"#, #"\mathbf{)}"#), (#"\mathnormal{(}"#, #"\mathit{)}"#),
        (#"\textstyle ("#, #"\scriptstyle )"#)
    ]
    for registry in [try RegistrySnapshot.featuresStretchDotlessV2(), try .featuresDisplayDotlessV2()] {
        for mode in [MathMode.inline, .display] {
            for (text, left, right) in positives {
                let doc = try KFraction.compile(text, registry, mode: mode)
                let f = try #require(try KFraction.owner(doc, .genfrac).generalizedFractionIntent)
                #expect(f.leftDelimiterID == left && f.rightDelimiterID == right)
                let core = try KFraction.core(doc, registry), xml = try XMLDocument(xmlString: core.markup)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo' and @fence='true']").compactMap(\.stringValue)
                    == [left, right].compactMap { $0 })
            }
            for (left, right) in ignored {
                let doc = try KFraction.compile(#"\genfrac{"# + left + "}{" + right + "}{}{}{a}{b}", registry, mode: mode)
                let f = try #require(try KFraction.owner(doc, .genfrac).generalizedFractionIntent)
                #expect(f.leftDelimiterID == nil && f.rightDelimiterID == nil)
                _ = try KFraction.core(doc, registry)
            }
            let compiler = TeXCompiler(registry: registry)
            for (text, code) in [(#"\genfrac{\undefinedDelimiter}{}{}{}{a}{b}"#, Diagnostic.Code.unsupportedFeature),
                                 (#"\genfrac{^}{}{}{}{a}{b}"#, .invalidSyntax)] {
                guard case .rejected(let errors) = try compiler.compile(KFraction.request(text, registry, mode: mode)) else {
                    Issue.record("Ignored metadata must still parse genuinely"); continue
                }
                #expect(errors.first?.code == code && !(errors.first?.spans.isEmpty ?? true))
            }
            let expensive = #"\genfrac{"# + String(repeating: "x", count: 32) + "}{}{}{}{a}{b}"
            guard case .rejected(let errors) = try compiler.compile(KFraction.request(expensive, registry, mode: mode,
                                                                                     budgets: .init(nodes: 8))) else {
                Issue.record("Discarded argument work must remain bounded"); continue
            }
            #expect(errors.first?.code == .resourceExhausted)
            let valid = try KFraction.request(positives[0].0, registry, mode: mode)
            let first = try compiler.compile(valid), second = try compiler.compile(valid)
            #expect(first == second)
        }
    }
}

@Test func k1V1SourceGapsAndLostParenthesesRemainHistoricallyAddressable() throws {
    for registry in [try RegistrySnapshot.featuresStretchDotless(), try .featuresDisplayDotless()] {
        let display = registry.identity == (try RegistrySnapshot.featuresDisplayDotlessIdentity)
        let expectedProducer = display ? "W18.B.TeX.features-display.v1" : "W18.B.TeX.features-stretch.v1"
        let expectedCore = display ? "W18.B.Core.features-display.v1" : "W18.B.Core.features-stretch.v1"
        for mode in [MathMode.inline, .display] {
            for text in [#"\genfrac{[}{]}{0pt}{1}{a}{b}"#, #"\cfrac[l]{a}{b}"#, #"\genfrac{\lparen}{}{}{}{a}{b}"#] {
                guard case .rejected(let errors) = try TeXCompiler(registry: registry).compile(KFraction.request(text, registry, mode: mode)) else {
                    Issue.record("Frozen v1 ordinary delimiter selection gap must not be silently repaired"); continue
                }
                #expect(errors.first?.code == .unsupportedFeature)
            }
            for text in [#"\genfrac{(}{)}{1pt}{0}{a}{b}"#, #"\genfrac{(}{}{}{}{a}{b}"#, #"\genfrac{}{)}{}{}{a}{b}"#] {
                guard case .compiled(let doc) = try TeXCompiler(registry: registry).compile(KFraction.request(text, registry, mode: mode)) else {
                    Issue.record("Original compiled v1 case must remain addressable"); continue
                }
                let f = try #require(try KFraction.owner(doc, .genfrac).generalizedFractionIntent)
                #expect(f.leftDelimiterID == nil && f.rightDelimiterID == nil)
                #expect(doc.draft.producer == .compatibilityCompiler(revision: expectedProducer))
                guard case .exported(let core) = try CoreExporter(registry: registry, middleSpacing: .classlessMiddle).export(doc, target: .candidate2025) else {
                    Issue.record("Original v1 Core remains independently available"); continue
                }
                #expect(core.stylesheetRevision == expectedCore)
                let xml = try XMLDocument(xmlString: core.markup)
                #expect(try xml.nodes(forXPath: "//*[local-name()='mo' and @fence='true']").isEmpty)
            }
        }
    }
}
