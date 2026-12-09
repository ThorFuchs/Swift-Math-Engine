import Foundation
import CryptoKit
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class OperatorDelimiterLayoutTests: XCTestCase {
    static func registry(combined: Bool = true) throws -> RegistrySnapshot {
        let name = combined ? "Combined-v1.json" : "S1-v2.json"
        let data = try Data(contentsOf: C04Support.repository.appendingPathComponent("Evidence/Admission/E10/Candidates/" + name))
        let manifest = try JSONDecoder().decode(RegistryManifest.self, from: data)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(digest, combined ? "9d74c0e0e05767e6898bee321ecf92a26a03d7db0c2ba91f7ae023c0efdc428d" : "6eaa739bee268170371bde3ff4ec23097828d44e9f51dcc8c8846488c35e6d42")
        return try .init(identity: .init(revision: manifest.revision, digest: SHA256Digest(digest)), manifest: manifest)
    }
    func testSelectedOperatorPlanesAndExactNativeCmap() throws {
        let registry = try Self.registry(), selection = try registry.operatorDelimiterSelection()
        XCTAssertEqual(selection.glyphRecipeIDs.count, 331)
        let provider = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: selection)
        defer { try? provider.close() }
        XCTAssertEqual(provider.producerRevision, KaTeXFontProvider.operatorDelimiterRevision)
        XCTAssertEqual(provider.metrics.producerRevision, KaTeXMetrics.operatorDelimiterRevision)
        var observed = Set<String>()
        for recipe in selection.glyphRecipes {
            let effective = try KaTeXMetrics.operatorCharacter(recipe)
            let face = KaTeXFace(fontFace: recipe.physicalFace)
            let prepared = try XCTUnwrap(provider.metrics.glyph(recipe.physicalScalar, face: face))
            let expected = try XCTUnwrap(KaTeXMetrics.physicalAdvance(recipe.physicalScalar, face: face))
            if recipe.metricPolicy == .multipleIntegralPhysicalAdvance { XCTAssertEqual(effective.advance, expected) }
            if recipe.metricPolicy == .operatorNameSubstitution {
                XCTAssertEqual(effective, KaTeXMetrics.character(recipe.physicalScalar, face: face))
            }
            let key = face.rawValue+"/"+String(recipe.physicalScalar)
            if observed.insert(key).inserted {
                _ = try provider.withVerifiedFont(face.fontID, pointSize: DrawingPoints(40)) { font in
                    var character = UniChar(recipe.physicalScalar), glyph = CGGlyph(0), advance = CGSize.zero
                    XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &character, &glyph, 1))
                    XCTAssertEqual(glyph, prepared.glyph.rawValue)
                    CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
                    XCTAssertEqual(advance.width / 40, expected, accuracy: 0.000001)
                }
            }
        }
        XCTAssertEqual(observed.count, 321)
        XCTAssertThrowsError(try KaTeXFontProvider(context: .fontStyles, operatorSelection: selection))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .operatorsAndDelimiters, selection: registry.fontStyleSelection()))
        XCTAssertThrowsError(try KaTeXFontProvider(context: .operatorsAndDelimiters, selection: RegistrySnapshot.fontsF2Dotless().fontStyleSelection(), operatorSelection: selection))
        let oldProvider = try KaTeXFontProvider(context: .fontStyles, selection: RegistrySnapshot.fontsF2Dotless().fontStyleSelection())
        defer { try? oldProvider.close() }
        XCTAssertNil(oldProvider.metrics.glyph(0x222c, face: .size2))
    }

    func testAll38RealSymbolSpellingsAndOrderedLimitsThroughActualBAndC() throws {
        let registry = try Self.registry(combined: false)
        let provider = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? provider.close() }
        let compiler = TeXCompiler(registry: registry)
        let definitions = OperatorDelimiterContract.operators.filter { $0.kind == .symbol }
        XCTAssertEqual(definitions.count, 38)
        var count = 0
        for definition in definitions { for suffix in [" x", "_{a}^{b}x", #"\limits_{ab}^{cd}x"#, #"\nolimits\limits_{a}^{b}x"#] {
            for mode in [MathMode.inline, .display] {
                let source = definition.input+suffix
                let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C09.symbol."+String(count), revision: 1),
                    text: source, profile: .katex019)), registry: registry.identity, mode: mode)
                guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Real symbol source rejected: "+source) }
                XCTAssertEqual(document.draft.sources, request.sources); XCTAssertEqual(document.draft.registry, registry.identity)
                XCTAssertEqual(document.draft.producer, .compatibilityCompiler(revision: compiler.producerRevision))
                let operators = document.draft.nodes.filter { $0.operatorIntent != nil }
                XCTAssertEqual(operators.count, 1)
                XCTAssertEqual(operators.first?.operatorIntent?.definitionID, definition.id)
                for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
                for size in [20.0,40.0] {
                    let input = try LayoutRequest(notation: document, profile: provider.context.layoutProfile, nominalSize: DrawingPoints(size), resources: provider.closure)
                    guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(input) else { return XCTFail("Real C symbol layout unavailable: "+source) }
                    XCTAssertEqual(result.request, input)
                    XCTAssertEqual(Set(result.displayList.knownNodes), Set(document.draft.nodes.map(\.id)))
                    XCTAssertEqual(result.displayList.resources, provider.closure)
                    let glyphs = result.displayList.operations.compactMap { operation -> GlyphRun? in
                        if case .glyphs(let run) = operation { return run }; return nil
                    }
                    let operatorID = try XCTUnwrap(operators.first?.id)
                    let operatorRun = try XCTUnwrap(glyphs.first { $0.node == operatorID })
                    XCTAssertEqual(operatorRun.font, (mode == .display && definition.growsInDisplay ? KaTeXFace.size2 : .size1).fontID)
                    count += 1
                }
            }
        }}
        XCTAssertEqual(count, 608)
    }

    /// Fixed notation is a separate control, never claimed as B source execution.
    func testFixedNullAndTallDelimiterGeometryUsesExactNodesAndBoundedPaths() throws {
        let registry = try Self.registry()
        let provider = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? provider.close() }
        var layouts = 0
        for definition in OperatorDelimiterContract.delimiters { for command in OperatorDelimiterContract.fixedCommands {
            let spelling = definition.input
            let source = SourceDocument(key: .init(documentID: "C09.fixed."+spelling, revision: 1), text: spelling, profile: .katex019)
            let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
            let node = NotationNode(id: .init(rawValue: 803), kind: .atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText,
                role: .symbol, atomClass: command.atomClass, variant: .normal), origin: origin,
                delimiterIntent: .init(definitionID: definition.id, side: .fixed, atomClass: command.atomClass,
                    size: .fixed(command: command.spelling, size: command.size)))
            let document = try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: registry.identity, mode: .display,
                producer: .manualContractFixture(id: "C09.fixed-delimiter"), root: node.id, nodes: [node], atomContractRevision: OperatorDelimiterContract.revision))
            for size in [20.0,40.0] {
            let request = try LayoutRequest(notation: document, profile: .rhoeTeXOperatorDelimiterV1, nominalSize: DrawingPoints(size), resources: provider.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else { return XCTFail("Fixed delimiter unavailable") }
            XCTAssertEqual(result.request, request)
            XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.operatorDelimiterRevision))
            XCTAssertEqual(result.displayList.knownNodes, [node.id])
            if spelling == "." {
                XCTAssertEqual(result.displayList.metrics.advance.value, 0)
                XCTAssertTrue(result.displayList.operations.isEmpty)
            } else { XCTAssertFalse(result.displayList.operations.isEmpty) }
            layouts += 1
            }
        }}
        XCTAssertEqual(layouts, 1696)
    }

    /// All53 exact tokens through a tall real tree. Source/Core remain notRun.
    func testAllAutomaticDelimiterFamiliesBeyondSize4WithGroupedAndLocalStyleMiddles() throws {
        let registry = try Self.registry()
        let provider = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? provider.close() }
        for definition in OperatorDelimiterContract.delimiters {
            let source = SourceDocument(key: .init(documentID: "C09.fixed.tall."+definition.id, revision: 1), text: definition.input, profile: .katex019)
            let origin = NotationOrigin(spans: [try source.span(0..<source.text.utf8.count)])
            let fenceID = NodeID(rawValue: 919), leftID = NodeID(rawValue: 11), rightID = NodeID(rawValue: 812)
            var nodes: [NotationNode] = []
            var next: UInt32 = 1400
            func append(_ kind: NotationKind, style: MathStyle? = nil) -> NodeID {
                next += 17
                let id = NodeID(rawValue: next)
                nodes.append(.init(id: id, kind: kind, origin: origin, mathStyle: style)); return id
            }
            var body = append(.atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic))
            for _ in 0..<5 {
                let denominator = append(.atom(text: "y", role: .identifier, atomClass: .ordinary, variant: .italic))
                body = append(.fraction(numerator: body, denominator: denominator, style: .display, bar: true))
            }
            let middleDefinition = try XCTUnwrap(registry.delimiterDefinition(for: "|"))
            let middle = NodeID(rawValue: 55), hidden = NodeID(rawValue: 77)
            func delimiterNode(_ id: NodeID, definition: DelimiterDefinition, side: DelimiterSide, atom: AtomClass,
                               participates: Bool, style: MathStyle? = nil) -> NotationNode {
                .init(id: id, kind: .atom(text: definition.logicalText.isEmpty ? "." : definition.logicalText, role: .symbol, atomClass: atom, variant: .normal),
                    origin: origin, mathStyle: style,
                    delimiterIntent: .init(definitionID: definition.id, side: side, atomClass: atom,
                        size: .automatic(fence: fenceID, participatesInSizing: participates)))
            }
            nodes += [delimiterNode(middle, definition: middleDefinition, side: .middle, atom: .ordinary, participates: true, style: .script),
                      delimiterNode(hidden, definition: middleDefinition, side: .middle, atom: .ordinary, participates: false)]
            let group = append(.group(hidden))
            body = append(.row([body,middle,group]))
            nodes += [delimiterNode(leftID, definition: definition, side: .left, atom: .open, participates: true),
                      delimiterNode(rightID, definition: definition, side: .right, atom: .close, participates: true),
                      .init(id: fenceID, kind: .row([leftID,body,rightID]), origin: origin,
                            fenceIntent: .init(left: leftID, body: body, right: rightID))]
            let document = try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: registry.identity, mode: .display,
                producer: .manualContractFixture(id: "C09.tall-delimiter-tree"), root: fenceID, nodes: nodes,
                atomContractRevision: OperatorDelimiterContract.revision))
            let request = try LayoutRequest(notation: document, profile: provider.context.layoutProfile, nominalSize: DrawingPoints(20), resources: provider.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics: provider.metrics).layout(request) else { return XCTFail("Tall fixed tree unavailable: "+definition.id) }
            XCTAssertEqual(Set(result.displayList.knownNodes),Set(nodes.map(\.id)))
            XCTAssertGreaterThan(result.displayList.metrics.ascent.value+result.displayList.metrics.descent.value,60)
            let middlePaths = result.displayList.operations.filter { operation in
                if case .fillPath(_,let node) = operation { return node == middle }; return false
            }
            XCTAssertEqual(middlePaths.count, 1)
            let hiddenPaths = result.displayList.operations.filter { operation in
                if case .fillPath(_,let node) = operation { return node == hidden }; return false
            }
            XCTAssertEqual(hiddenPaths.count, 1)
        }
    }

    func testRealNamesCompoundsAndOwnedDelimiterTreesPreserveSourceIdentity() throws {
        let registry = try Self.registry(), compiler = TeXCompiler(registry: registry)
        let owner = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        let sources = [#"\operatorname{foo-bar} x"#, #"\operatorname{a*b}_x y"#,
            #"\operatorname*{arg\,max}_{x}^{n} y"#, #"\limsup_{n}^{k}x"#, #"\plim_{n}x"#,
            #"\Biggl\{x\Biggr\}"#, #"\left(a\middle|b\right]"#,
            #"\left.\frac{x}{y}\right|"#, #"\left(a{\middle|}b\right)"#,
            #"\left(\frac{\displaystyle\frac{\displaystyle\frac{a}{b}}{c}}{d}\middle|x\right)"#,
            #"{\scriptstyle\left[\frac{x}{y}\right]}"#]
        for (index, source) in sources.enumerated() { for mode in [MathMode.inline,.display] {
            let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C09.real.tree."+String(index), revision: 1),
                text: source, profile: .katex019)), registry: registry.identity, mode: mode)
            guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Real B tree rejected: "+source) }
            XCTAssertEqual(document.draft.sources,request.sources)
            for node in document.draft.nodes { try document.draft.sources.validate(node.origin) }
            let input = try LayoutRequest(notation: document, profile: owner.context.layoutProfile, nominalSize: DrawingPoints(20), resources: owner.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(input) else { return XCTFail("Real C tree unavailable: "+source) }
            XCTAssertEqual(result.request,input)
            XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        }}
    }

    func testAll40ClosedBuiltinNamesAndOnlyTypedBoldSymbolFaceException() throws {
        let registry = try Self.registry(), compiler = TeXCompiler(registry: registry)
        let owner = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        let definitions = OperatorDelimiterContract.operators.filter { $0.kind == .builtInName }
        XCTAssertEqual(definitions.count,40)
        for definition in definitions { for mode in [MathMode.inline,.display] {
            for control in ["",#"\limits"#,#"\nolimits"#] {
                let source = definition.input+control+"_{a}^{b}x"
                let request = try CompileRequest(sources: .init(primary: .init(key: .init(documentID: "C09.builtin."+definition.id, revision: 1), text: source, profile: .katex019)),
                    registry: registry.identity, mode: mode)
                guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Builtin source rejected") }
                let input = try LayoutRequest(notation: document, profile: owner.context.layoutProfile, nominalSize: DrawingPoints(20), resources: owner.closure)
                guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(input) else { return XCTFail("Builtin native unsupported: "+source) }
                let id = try XCTUnwrap(document.draft.nodes.first { $0.operatorIntent?.definitionID == definition.id }?.id)
                let fonts = result.displayList.operations.compactMap { operation -> FontID? in
                    if case .glyphs(let run) = operation, run.node == id { return run.font }; return nil
                }
                XCTAssertEqual(fonts,Array(repeating:KaTeXFace.main.fontID,count:definition.logicalText.unicodeScalars.count))
            }
        }}
        for (source,face) in [(#"\boldsymbol{\sin x}"#,KaTeXFace.mainBold),
                              (#"\mathbf{\sin x}"#,.main),(#"\mathit{\sin x}"#,.main),
                              (#"\boldsymbol{\mathit{\sin x}}"#,.main),(#"\mathit{\boldsymbol{\sin x}}"#,.mainBold)] {
            let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C09.builtin.scoped",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:.display)
            guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Scoped builtin source rejected") }
            let input = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(input) else { return XCTFail("Scoped builtin unavailable") }
            let id = try XCTUnwrap(document.draft.nodes.first { $0.operatorIntent?.definitionID == #"\sin"# }?.id)
            let fonts = result.displayList.operations.compactMap { operation -> FontID? in
                if case .glyphs(let run) = operation,run.node == id { return run.font }; return nil
            }
            XCTAssertEqual(fonts,Array(repeating:face.fontID,count:3),source)
        }
    }

    func testSingleCharacterMathopAxisAndCorrectionFollowIndependentTeXAcrossGroups() throws {
        let registry = try Self.registry(), compiler = TeXCompiler(registry: registry)
        let owner = try KaTeXFontProvider(context: .operatorsAndDelimiters, operatorSelection: registry.operatorDelimiterSelection())
        defer { try? owner.close() }
        for source in [#"\mathop{x}"#,#"\mathop{{x}}"#,#"\mathop x"#] {
            let request = try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C09.mathop.single",revision:1),text:source,profile:.katex019)),registry:registry.identity,mode:.display)
            guard case .compiled(let document) = try compiler.compile(request) else { return XCTFail("Single-character mathop source rejected") }
            let input = try LayoutRequest(notation:document,profile:owner.context.layoutProfile,nominalSize:DrawingPoints(20),resources:owner.closure)
            guard case .laidOut(let result) = try KaTeXLayout(metrics:owner.metrics).layout(input) else { return XCTFail("Single-character mathop unavailable") }
            let glyphs = result.displayList.operations.compactMap { operation -> GlyphRun? in if case .glyphs(let run) = operation { return run }; return nil }
            let glyph = try XCTUnwrap(glyphs.first?.glyphs.first)
            // TeX Live cmmi10 showbox independently yields ht4.65277pt for all3.
            XCTAssertEqual(glyph.position.y.value,0.6944,accuracy:0.0001)
            XCTAssertEqual(result.displayList.metrics.ascent.value,9.3056,accuracy:0.0001)
            XCTAssertEqual(Set(result.displayList.knownNodes),Set(document.draft.nodes.map(\.id)))
        }
    }
}
