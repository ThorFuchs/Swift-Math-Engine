import SwiftMathModel

/// Six fixed notation diagnostics, not a source parser or compiler substitute.
/// Every origin deliberately covers the whole manual fixture; actual B origins
/// are inspected only in the separate real-source path. IDs/order are permuted.
enum C06ManualCompositions {
    static func make(id: String, source: String, mode: MathMode, registry: RegistryIdentity,
                     budgets: EngineBudgets = .init()) throws -> ValidatedNotationDocument {
        let document = SourceDocument(key: .init(documentID: "C06.manual-composition." + id, revision: 1), text: source, profile: .katex019)
        let origin = NotationOrigin(spans: [try document.span(0..<source.utf8.count)])
        var nodes: [NotationNode] = []
        func add(_ kind: NotationKind, face: KaTeXAtomFace? = nil) -> NodeID {
            let id = NodeID(rawValue: UInt32(701 + nodes.count * 29))
            nodes.append(.init(id: id, kind: kind, origin: origin, compatibilityFace: face)); return id
        }
        func atom(_ text: String, _ face: KaTeXAtomFace) -> NodeID {
            add(.atom(text: text, role: .identifier, atomClass: .ordinary,
                variant: face == .mathItalic || face == .mainItalic ? .italic : .normal), face: face)
        }
        func digit(_ text: String) -> NodeID { add(.atom(text: text, role: .number, atomClass: .ordinary, variant: .normal)) }
        func plus() -> NodeID { add(.atom(text: "+", role: .symbol, atomClass: .binary, variant: .normal)) }
        func row(_ ids: [NodeID]) -> NodeID { add(.row(ids)) }
        func sum(_ atoms: [NodeID]) -> NodeID {
            var body: [NodeID] = []
            for atom in atoms { if !body.isEmpty { body.append(plus()) }; body.append(atom) }
            return row(body)
        }
        func paired(_ atoms: [NodeID]) -> NodeID {
            sum(atoms.map { base in add(.scripts(base: base, lower: digit("2"), upper: digit("3"), placement: .side)) })
        }
        let root: NodeID
        switch id {
        case "paired-primary": root = paired([atom("Γ", .mainRegular), atom("α", .mathItalic), atom("β", .mathItalic), atom("φ", .mathItalic)])
        case "paired-ams": root = paired([atom("ϝ", .amsRegular), atom("ϰ", .amsRegular)])
        case "paired-main-italic": root = paired([atom("Γ", .mainItalic), atom("Ω", .mainItalic)])
        case "fraction-all-faces":
            let n = sum([atom("Γ", .mainItalic), atom("ϝ", .amsRegular)])
            let d = sum([atom("α", .mathItalic), atom("Γ", .mainRegular)])
            root = add(.fraction(numerator: n, denominator: d, style: .inherited, bar: true))
        case "root-primary": root = add(.radical(radicand: sum([atom("α", .mathItalic), atom("Γ", .mainRegular)]), index: digit("4")))
        case "variants": root = sum([atom("ϵ", .mathItalic), atom("ε", .mathItalic), atom("ϕ", .mathItalic), atom("φ", .mathItalic), atom("ϑ", .mathItalic), atom("θ", .mathItalic)])
        default: throw ContractError.invalid("Unknown fixed manual C06 composition")
        }
        return try .init(.init(sources: .init(primary: document), registry: registry, mode: mode,
            producer: .manualContractFixture(id: "C06.fixed-Greek-composition." + id), root: root, nodes: nodes.reversed()), budgets: budgets)
    }
}
