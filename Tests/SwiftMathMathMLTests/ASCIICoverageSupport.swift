// B05 test/development controls, never a production dependency or fixture catalogue.
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathMathML

enum ASCIICoverage {
    static let ordinary = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
    static let script = "Q_f^g+p_q^Q"
    static let trivia = "% 😀\n"
    static let digitNames = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    static var probes: [(id: String, source: String)] {
        ordinary.map { ("scalar-" + String($0), String($0)) } + [
            ("literal-digits", "0123456789"), ("paired-scripts", script),
            ("fraction-scripts", "\\frac{Q_f^g}{p_q^Q}"), ("primitive-fraction", "\\frac47"),
            ("fraction-digits", "\\frac{47}{Q}"), ("absent-index", "\\sqrt Q"),
            ("empty-index", "\\sqrt[]Q"), ("degree-digits", "\\sqrt[47]{Q_f}"),
            ("degree-scalar", "\\sqrt[4]Q"), ("unicode-trivia", trivia + script)
        ]
    }
    static func candidate() throws -> RegistrySnapshot {
        let data = try Data(contentsOf: RegistryCoverage.repository.appendingPathComponent("Tests/Fixtures/Registry/A04.registry.json"))
        let digest = RegistryCoverage.digest(data)
        try RegistryCoverage.require(digest == "56976dafd4cea06a153bf2206960e8cb2ea224409455ae37db2682f80347a05c", "A04 candidate bytes")
        let manifest = try JSONDecoder().decode(RegistryManifest.self, from: data)
        return try .init(identity: .init(revision: manifest.revision, digest: .init(digest)), manifest: manifest)
    }
    static func request(id: String, source: String, registry: RegistrySnapshot, mode: MathMode) throws -> CompileRequest {
        try .init(sources: .init(primary: .init(key: .init(documentID: "B05.research." + id, revision: 1),
            text: source, profile: .katex019)), registry: registry.identity, mode: mode)
    }

    // These finite expectations encode independently specified cases and the
    // pinned single-scalar ordinary registration rule, not a general source parser.
    static func expected(_ probe: (id: String, source: String), request: CompileRequest) throws -> ValidatedNotationDocument {
        let shift = probe.id == "unicode-trivia" ? trivia.utf8.count : 0
        let source = request.sources.primary
        var nodes: [NotationNode] = []
        func add(_ kind: NotationKind, _ range: Range<Int>, _ recipe: String) throws -> NodeID {
            let id = NodeID(rawValue: UInt32(1001 + nodes.count * 17))
            let span = try source.span((range.lowerBound + shift)..<(range.upperBound + shift))
            nodes.append(.init(id: id, kind: kind, origin: .init(spans: [span], recipeID: recipe)))
            return id
        }
        func atom(_ text: String, _ offset: Int) throws -> NodeID {
            let digit = text.utf8.count == 1 && (48...57).contains(text.utf8.first!)
            let plus = text == "+"
            let recipe = digit ? "symbol:digit-" + digitNames[Int(text)!] : plus ? "symbol:plus" : "symbol:letter-" + text
            return try add(.atom(text: text, role: digit ? .number : plus ? .symbol : .identifier,
                atomClass: plus ? .binary : .ordinary, variant: digit || plus ? .normal : .italic),
                offset..<(offset + text.utf8.count), recipe)
        }
        func row(_ children: [NodeID], _ range: Range<Int>) throws -> NodeID { try add(.row(children), range, "row") }
        func group(_ body: NodeID, _ range: Range<Int>, optional: Bool = false) throws -> NodeID {
            try add(.group(body), range, optional ? "optional-math-argument" : "math-group")
        }
        func scripts(_ base: String, _ lower: String, _ upper: String, _ start: Int) throws -> NodeID {
            try add(.scripts(base: atom(base, start), lower: atom(lower, start + 2), upper: atom(upper, start + 4),
                placement: .side), start..<(start + 5), "scripts")
        }
        let root: NodeID
        if probe.source.utf8.count == 1 && ordinary.contains(probe.source) {
            root = try atom(probe.source, 0)
        } else {
            switch probe.id {
            case "literal-digits":
                root = try row(Array("0123456789").enumerated().map { try atom(String($0.element), $0.offset) }, 0..<10)
            case "paired-scripts", "unicode-trivia":
                root = try row([scripts("Q", "f", "g", 0), atom("+", 5), scripts("p", "q", "Q", 6)], 0..<11)
            case "fraction-scripts":
                root = try add(.fraction(numerator: group(scripts("Q", "f", "g", 6), 5..<12),
                    denominator: group(scripts("p", "q", "Q", 13), 12..<19), style: .inherited, bar: true), 0..<19, "fraction")
            case "primitive-fraction":
                root = try add(.fraction(numerator: group(atom("4", 5), 5..<6), denominator: group(atom("7", 6), 6..<7),
                    style: .inherited, bar: true), 0..<7, "fraction")
            case "fraction-digits":
                root = try add(.fraction(numerator: group(row([atom("4", 6), atom("7", 7)], 6..<8), 5..<9),
                    denominator: group(atom("Q", 10), 9..<12), style: .inherited, bar: true), 0..<12, "fraction")
            case "absent-index":
                root = try add(.radical(radicand: atom("Q", 6), index: nil), 0..<7, "radical")
            case "empty-index":
                let index = try group(row([], 6..<6), 5..<7, optional: true)
                root = try add(.radical(radicand: group(atom("Q", 7), 7..<8), index: index), 0..<8, "radical")
            case "degree-digits":
                let index = try group(row([atom("4", 6), atom("7", 7)], 6..<8), 5..<9, optional: true)
                let body = try add(.scripts(base: atom("Q", 10), lower: atom("f", 12), upper: nil, placement: .side), 10..<13, "scripts")
                root = try add(.radical(radicand: group(body, 9..<14), index: index), 0..<14, "radical")
            case "degree-scalar":
                let index = try group(atom("4", 6), 5..<8, optional: true)
                root = try add(.radical(radicand: group(atom("Q", 8), 8..<9), index: index), 0..<9, "radical")
            default: throw ContractError.invalid("No independent B05 expectation")
            }
        }
        return try .init(.init(sources: request.sources, registry: request.registry, mode: request.mode,
            producer: .manualContractFixture(id: "B05.independent." + probe.id), root: root, nodes: Array(nodes.reversed())), budgets: request.budgets)
    }
    static func ordered(_ document: ValidatedNotationDocument) -> [NotationNode] {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var stack = [document.draft.root], result: [NotationNode] = []
        while let id = stack.popLast() {
            let node = nodes[id]! // Shared validation has admitted a closed rooted tree.
            result.append(node); stack.append(contentsOf: node.kind.children.reversed())
        }
        return result
    }
    static func check(_ probe: (id: String, source: String), registry: RegistrySnapshot, mode: MathMode) throws
        -> (CompileRequest, ValidatedNotationDocument, CoreExportBundle, ValidatedNotationDocument) {
        let input = try request(id: probe.id, source: probe.source, registry: registry, mode: mode)
        let compiler = TeXCompiler(registry: registry)
        guard case .compiled(let actual) = try compiler.compile(input) else { throw ContractError.invalid("ASCII probe rejected: " + probe.id) }
        let manual = try expected(probe, request: input)
        try RegistryCoverage.require(try RegistryCoverage.rooted(actual) == RegistryCoverage.rooted(manual), "independent ASCII tree/spans")
        try RegistryCoverage.require(ordered(actual).map(\.origin) == ordered(manual).map(\.origin), "complete ASCII recipes/origins")
        try RegistryCoverage.require(actual.draft.sources == input.sources && actual.draft.registry == input.registry
            && actual.draft.mode == input.mode && actual.budgets == input.budgets
            && actual.draft.producer == .compatibilityCompiler(revision: TeXCompiler.revision), "ASCII metadata")
        let unicodeDelta = probe.id == "unicode-trivia" ? trivia.utf8.count - trivia.utf16.count : 0
        for node in actual.draft.nodes {
            let span = node.origin.spans[0]
            try input.sources.validate(node.origin)
            try RegistryCoverage.require(try input.sources.primary.utf16Range(span) == (span.start - unicodeDelta)..<(span.end - unicodeDelta), "ASCII UTF16 range")
        }
        try RegistryCoverage.require(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(actual)) == actual, "ASCII roundtrip")
        for (id, source, code) in [("syntax", "Q^^f", Diagnostic.Code.invalidSyntax), ("unsupported", "\\B05unknown", .unsupportedFeature)] {
            let bad = try request(id: id, source: source, registry: registry, mode: mode)
            guard case .rejected(let errors) = try compiler.compile(bad), errors.first?.code == code else {
                throw ContractError.invalid("ASCII exclusion class changed")
            }
            for error in errors { for span in error.spans { try bad.sources.primary.validate(span) } }
            try RegistryCoverage.require(try InspectionEncoding.encode(compiler.compile(input)) == InspectionEncoding.encode(CompileOutcome.compiled(actual)), "ASCII repeated state after failure")
        }
        guard case .exported(let core) = try CoreExporter(registry: registry).export(actual, target: .candidate2025) else {
            throw ContractError.invalid("ASCII Core unsupported: " + probe.id)
        }
        try RegistryCoverage.require(core.notation == actual && core.css.isEmpty && core.resourceDependencies.isEmpty, "ASCII Core input/capability")
        let xml = try XMLDocument(xmlString: core.markup)
        let atoms = try xml.nodes(forXPath: "//*[local-name()='mi' or local-name()='mn' or local-name()='mo']")
        let expectedAtoms = ordered(manual).compactMap { n -> (String, String)? in
            guard case .atom(let text, let role, _, _) = n.kind else { return nil }
            return (text, role == .number ? "mn" : role == .identifier ? "mi" : "mo")
        }
        try RegistryCoverage.require(atoms.count == expectedAtoms.count, "Core scalar atom boundaries")
        for (element, expected) in zip(atoms, expectedAtoms) {
            try RegistryCoverage.require(element.stringValue == expected.0 && element.name == expected.1, "Core atom order/role")
        }
        let annotation = try xml.nodes(forXPath: "//*[local-name()='annotation']").first?.stringValue ?? ""
        try RegistryCoverage.require(annotation.utf8.elementsEqual(probe.source.utf8), "Core exact source annotation")
        let roots = try xml.nodes(forXPath: "//*[local-name()='mroot']")
        if probe.id == "absent-index" { try RegistryCoverage.require(roots.isEmpty, "absent index became present") }
        if ["empty-index", "degree-digits", "degree-scalar"].contains(probe.id) { try RegistryCoverage.require(roots.count == 1, "present index disappeared") }
        return (input, actual, core, manual)
    }
}
