import SwiftMathModel

/// A bounded pass over the one validated flat tree. The public selected
/// projector uses these actual inherited scopes for builtin labels; it must
/// not infer a face from glyph availability or repeatedly search ancestors.
enum OpenTypeOperatorScopes {
    static func alphabets(_ document: ValidatedNotationDocument) throws -> [NodeID: MathAlphabet] {
        let nodes = Dictionary(uniqueKeysWithValues: document.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, MathAlphabet?)] = [(document.draft.root, nil)]
        var result: [NodeID: MathAlphabet] = [:]
        var remaining = document.draft.nodes.count
        while let (id, inherited) = pending.popLast() {
            guard remaining > 0, let node = nodes[id] else {
                throw OpenTypeProjectionFailure(code: .invalidNotation, nodeID: id,
                    message: "Operator scope traversal differs from the validated tree")
            }
            remaining -= 1
            let alphabet = node.fontScope ?? inherited
            if node.operatorIntent?.definition?.kind == .builtInName, let alphabet {
                result[id] = alphabet
            }
            // Table cells establish the same alphabet boundary as the source
            // parser and Model validation. An outer wrapper must not silently
            // turn a cell's default function label into a bold one.
            let childAlphabet: MathAlphabet?
            if case .table = node.kind { childAlphabet = nil } else { childAlphabet = alphabet }
            for child in node.kind.children.reversed() { pending.append((child, childAlphabet)) }
        }
        guard remaining == 0 else {
            throw OpenTypeProjectionFailure(code: .invalidNotation,
                message: "Operator scope traversal left detached validated nodes")
        }
        return result
    }
}
