// B04 test/evidence support only. No production target consumes fixtures or this file.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathContractFixtures
import SwiftMathTeX
import SwiftMathMathML

enum RegistryCoverage {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static func require(_ condition: Bool, _ reason: String) throws {
        if !condition { throw ContractError.invalid("B04 control: " + reason) }
    }
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func candidate() throws -> RegistrySnapshot {
        let data = try Data(contentsOf: repository.appendingPathComponent("Tests/Fixtures/Registry/A03.registry.json"))
        let hash = digest(data)
        try require(hash == "26f33092b9ff90c9465c32b0fbbe7cb7a5a945ce0c35772047ba1926c554bcbf", "candidate bytes")
        let manifest = try JSONDecoder().decode(RegistryManifest.self, from: data)
        return try .init(identity: .init(revision: manifest.revision, digest: .init(hash)), manifest: manifest)
    }
    static func request(_ id: String, registry: RegistrySnapshot) throws -> CompileRequest {
        let catalog = try FixtureCatalog.load()
        try FixtureCatalogAdmission.current().validate(catalog)
        guard let fixture = catalog.groups.flatMap(\.fixtures).first(where: { $0.id == id }) else {
            throw ContractError.invalid("Missing sole-catalogue input " + id)
        }
        return try .init(sources: .init(primary: .init(key: .init(documentID: id, revision: 1),
            text: fixture.source, profile: .katex019)), registry: registry.identity,
            mode: fixture.displayMode ? .display : .inline)
    }

    // Independently enumerated expected trees. IDs/order deliberately differ from
    // compiler allocation. This is test-only manual notation, never a source result.
    static func expected(_ id: String, request: CompileRequest) throws -> ValidatedNotationDocument {
        let source = request.sources.primary
        func key(_ n: UInt32) -> NodeID { .init(rawValue: 900 + n * 7) }
        func node(_ n: UInt32, _ kind: NotationKind, _ range: Range<Int>) throws -> NotationNode {
            try .init(id: key(n), kind: kind, origin: .init(spans: [source.span(range)]))
        }
        func atom(_ n: UInt32, _ text: String, _ offset: Int) throws -> NotationNode {
            let digit = "123".contains(text)
            let symbol = text == "+" || text == "="
            return try node(n, .atom(text: text, role: digit ? .number : symbol ? .symbol : .identifier,
                atomClass: text == "+" ? .binary : text == "=" ? .relation : .ordinary,
                variant: digit || symbol ? .normal : .italic), offset..<(offset + 1))
        }
        let nodes: [NotationNode]
        switch id {
        case "g00-f02":
            try require(source.text.utf8.elementsEqual("a+b=c".utf8), "f02 source changed")
            nodes = try [node(0, .row([key(1), key(2), key(3), key(4), key(5)]), 0..<5),
                atom(1, "a", 0), atom(2, "+", 1), atom(3, "b", 2), atom(4, "=", 3), atom(5, "c", 4)]
        case "g00-f04":
            try require(source.text.utf8.elementsEqual("x_i^2+y_j^3".utf8), "f04 source changed")
            nodes = try [node(0, .row([key(1), key(5), key(6)]), 0..<11),
                node(1, .scripts(base: key(2), lower: key(3), upper: key(4), placement: .side), 0..<5),
                atom(2, "x", 0), atom(3, "i", 2), atom(4, "2", 4), atom(5, "+", 5),
                node(6, .scripts(base: key(7), lower: key(8), upper: key(9), placement: .side), 6..<11),
                atom(7, "y", 6), atom(8, "j", 8), atom(9, "3", 10)]
        case "g04-f07":
            try require(source.text.utf8.elementsEqual("\\sqrt[3]{x+y}".utf8), "f07 source changed")
            nodes = try [node(0, .radical(radicand: key(1), index: key(6)), 0..<13),
                node(1, .group(key(2)), 8..<13), node(2, .row([key(3), key(4), key(5)]), 9..<12),
                atom(3, "x", 9), atom(4, "+", 10), atom(5, "y", 11),
                node(6, .group(key(7)), 5..<8), atom(7, "3", 6)]
        case "g00-f03", "g00-f05":
            let fixed = try ContractFixtures.notation(fixtureID: id)
            try require(source == fixed.draft.sources.primary, "frozen independent source identity")
            return try .init(.init(sources: request.sources, registry: request.registry, mode: request.mode,
                producer: fixed.draft.producer, root: fixed.draft.root, nodes: Array(fixed.draft.nodes.reversed())),
                budgets: request.budgets)
        default: throw ContractError.invalid("No enumerated B04 control for " + id)
        }
        return try .init(.init(sources: request.sources, registry: request.registry, mode: request.mode,
            producer: .manualContractFixture(id: "B04.enumerated." + id), root: key(0), nodes: Array(nodes.reversed())),
            budgets: request.budgets)
    }

    static func rooted(_ document: ValidatedNotationDocument) throws -> Data {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var stack = [document.draft.root]
        var ordered: [NotationNode] = []
        while let id = stack.popLast() {
            guard let n = nodes[id] else { throw ContractError.invalid("Missing rooted control node") }
            ordered.append(n); stack.append(contentsOf: n.kind.children.reversed())
        }
        let ids = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element.id, NodeID(rawValue: UInt32($0.offset))) })
        func map(_ id: NodeID) -> NodeID { ids[id]! } // Shared validation already admits a closed tree.
        let normalized = ordered.map { n -> NotationNode in
            let kind: NotationKind
            switch n.kind {
            case .atom, .largeOperator: kind = n.kind
            case .row(let children): kind = .row(children.map(map))
            case .group(let body): kind = .group(map(body))
            case .fraction(let a, let b, let style, let bar): kind = .fraction(numerator: map(a), denominator: map(b), style: style, bar: bar)
            case .radical(let body, let index): kind = .radical(radicand: map(body), index: index.map(map))
            case .scripts(let body, let low, let high, let placement):
                kind = .scripts(base: map(body), lower: low.map(map), upper: high.map(map), placement: placement)
            case .table(let rows, let intent): kind = .table(rows: rows.map { $0.map(map) }, intent: intent)
            }
            return .init(id: map(n.id), kind: kind, origin: .init(spans: n.origin.spans, expansions: n.origin.expansions))
        }
        return try InspectionEncoding.encode(normalized)
    }

    static func check(_ id: String, registry: RegistrySnapshot) throws -> (CompileRequest, ValidatedNotationDocument, CoreExportBundle) {
        let input = try request(id, registry: registry)
        let compiler = TeXCompiler(registry: registry)
        guard case .compiled(let actual) = try compiler.compile(input) else { throw ContractError.invalid("Coverage input rejected " + id) }
        let manual = try expected(id, request: input)
        try require(try rooted(actual) == rooted(manual), "independent rooted kinds/attachments/ranges " + id)
        try require(actual.draft.sources == input.sources && actual.draft.registry == input.registry
            && actual.draft.mode == input.mode && actual.budgets == input.budgets
            && actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.revision), "identity/producer")
        for n in actual.draft.nodes {
            try require(n.origin.spans.count == 1 && n.origin.expansions.isEmpty, "direct origins")
            let span = n.origin.spans[0]
            try input.sources.primary.validate(span)
            // These exact catalogue controls are ASCII. UTF16 must equal the enumerated byte range.
            try require(try input.sources.primary.utf16Range(span) == span.start..<span.end, "UTF16 coordinates")
            let recipe: String
            switch n.kind {
            case .atom(let text, _, _, _):
                guard let symbol = registry.symbol(for: text) else { throw ContractError.invalid("Missing expected atom recipe") }
                recipe = "symbol:" + symbol.id
            case .row: recipe = "row"
            case .group: recipe = try input.sources.primary.slice(span).hasPrefix("[") ? "optional-math-argument" : "math-group"
            case .fraction: recipe = "fraction"
            case .radical: recipe = "radical"
            case .scripts: recipe = "scripts"
            case .largeOperator: recipe = "large-operator"
            case .table: throw ContractError.invalid("Unexpected table in frozen first-slice control " + id)
            }
            try require(n.origin.recipeID == recipe, "recipe " + id)
        }
        try require(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(actual)) == actual, "roundtrip")
        _ = try compiler.compile(request("g15-f09", registry: registry))
        try require(try InspectionEncoding.encode(compiler.compile(input)) == InspectionEncoding.encode(CompileOutcome.compiled(actual)), "fresh state/repeated result")
        guard case .exported(let bundle) = try CoreExporter(registry: registry).export(actual, target: .candidate2025) else {
            throw ContractError.invalid("Independent Core rejected " + id)
        }
        try require(bundle.notation == actual && bundle.coreSnapshot == .candidate2025
            && bundle.css.isEmpty && bundle.resourceDependencies.isEmpty, "Core input/capability")
        let xml = try XMLDocument(xmlString: bundle.markup)
        if id == "g00-f04" {
            let scripts = try xml.nodes(forXPath: "//*[local-name()='msubsup']")
            try require(scripts.count == 2 && scripts[0].stringValue == "xi2" && scripts[1].stringValue == "yj3", "Core paired script order")
        } else if id == "g04-f07" {
            let roots = try xml.nodes(forXPath: "//*[local-name()='mroot']")
            let children = roots.first?.children?.compactMap { $0 as? XMLElement } ?? []
            try require(roots.count == 1 && children.count == 2 && children[0].stringValue == "x+y"
                && children[1].stringValue == "3", "Core radicand/index order")
        } else if id == "g00-f02" {
            let atoms = try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mo']")
            try require(atoms.map { $0.stringValue ?? "" } == ["a", "+", "b", "=", "c"], "Core arithmetic order")
        }
        return (input, actual, bundle)
    }
}
