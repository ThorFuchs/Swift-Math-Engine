import SwiftMathModel

// Request-local namespace for the text/macro frontend under construction.
// It deliberately does not install itself into any historical compiler profile.
// Source spellings are keyed by bytes, not Swift's canonically equivalent String
// equality: a token's actual authored identity must not be silently normalized.
struct TextMacroNamespace {
    enum Primitive: Equatable {
        case relax
    }
    enum Meaning: Equatable {
        case authored(UInt32) // A definition can have an empty replacement.
        case primitive(Primitive)
        case frozenToken(UInt32)
    }
    private enum Previous {
        case undefined
        case bound(Meaning)
    }
    private struct Scope {
        var undo: [[UInt8]: Previous] = [:]
    }
    private var current: [[UInt8]: Meaning] = [:]
    private var scopes: [Scope] = []
    /// KaTeX's globalGroup: an assignment outside every group is global.
    var globalGroup = false
    /// The global assignments, in the order of their last assignment: what
    /// KaTeX writes into the caller's macros object.
    private(set) var globals: [(name: String, meaning: Meaning)] = []

    func lookup(_ name: String) -> Meaning? {
        current[Array(name.utf8)]
    }

    mutating func enterScope(work: inout TextMacroWorkBudget) throws {
        // One namespace record, then one live frame. If the second debit fails,
        // compilation terminates and no new scope is installed.
        try work.charge(.tokens)
        try work.charge(.depth)
        scopes.append(Scope())
    }

    mutating func leaveScope(work: inout TextMacroWorkBudget) throws {
        guard let scope = scopes.last else {
            throw ContractError.invalid("Macro namespace scope underflow")
        }
        try work.leaveFrames()
        for (name, previous) in scope.undo {
            switch previous {
            case .undefined: current.removeValue(forKey: name)
            case .bound(let meaning): current[name] = meaning
            }
        }
        scopes.removeLast()
    }

    mutating func assign(_ name: String, meaning: Meaning, global: Bool,
                         work: inout TextMacroWorkBudget) throws {
        guard !name.isEmpty else { throw ContractError.invalid("Empty macro binding name") }
        let key = Array(name.utf8)
        let needsUndo = !global && !scopes.isEmpty && scopes[scopes.count - 1].undo[key] == nil
        // Each binding and newly retained undo record consumes token work before
        // namespace mutation. An empty authored replacement is still a binding.
        // KaTeX's global assignment also retains the new value in the
        // innermost undo map, so a later local write uses that same record.
        let charge = global ? scopes.count + 1 + (scopes.isEmpty ? 0 : 1) : (needsUndo ? 2 : 1)
        try work.charge(.tokens, amount: charge)
        if global {
            // A global assignment survives the exit of every currently open
            // scope. Its top record also protects it from later local writes.
            for index in scopes.indices { scopes[index].undo.removeValue(forKey: key) }
            if !scopes.isEmpty { scopes[scopes.count - 1].undo[key] = .bound(meaning) }
        } else if needsUndo {
            scopes[scopes.count - 1].undo[key] = current[key].map(Previous.bound) ?? .undefined
        }
        current[key] = meaning
        if global || (globalGroup && scopes.isEmpty) {
            globals.removeAll { $0.name.utf8.elementsEqual(name.utf8) }
            globals.append((name, meaning))
        }
    }
}
