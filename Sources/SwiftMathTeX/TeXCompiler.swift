// KaTeX-derived port portions: see the MIT notice in TeXLexer.swift.
import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathNotation

/// The released first-slice compatibility subset, with isolated state per call.
/// No author macro or package loader is installed. Registry capability declarations
/// are not treated as proof that an algorithm has been implemented.
package struct TeXCompiler: CompatibilityCompiling {
    /// Frozen legacy contexts keep their producer and serialized output contract.
    package static let revision = "W01.B.TeX.v2"
    package let registry: RegistrySnapshot
    let fontRecipes: [FontRecipeKey: FontAtomRecipe]
    package var producerRevision: String {
        registry.isEverydaySource ? SourceContract.compilerProducer : Self.revision
    }

    package init(registry: RegistrySnapshot) {
        self.registry = registry
        self.fontRecipes = FontRecipeIndexCache.shared.index(registry: registry.identity, recipeIDs: registry.manifest.fontStyle?.recipeIDs ?? [])
    }

    /// Resolution index of the selected font recipes. Building it encodes every
    /// recipe, so it is built once per selection and then shared.
    static func fontRecipeIndex(selection: Set<String>) -> [FontRecipeKey: FontAtomRecipe] {
        var index: [FontRecipeKey: FontAtomRecipe] = [:]
        var ambiguous = Set<FontRecipeKey>()
        for recipe in FontStyleContract.recipes where selection.contains(recipe.id) {
            guard let key = try? FontRecipeKey(source: recipe.source, alphabet: recipe.requestedAlphabet) else { continue }
            if index.updateValue(recipe, forKey: key) != nil { ambiguous.insert(key) }
        }
        // A duplicate resolution key cannot silently choose a recipe by table order.
        for key in ambiguous { index.removeValue(forKey: key) }
        return index
    }

    package func compile(_ request: CompileRequest) throws -> CompileOutcome {
        let source = request.sources.primary
        func reject(_ code: Diagnostic.Code, _ message: String, _ range: Range<Int>) -> CompileOutcome {
            .rejected([.init(code: code, severity: .error, component: .source, sourceProfile: source.profile,
                spans: [.init(source: source.key, start: range.lowerBound, end: range.upperBound)], message: message)])
        }
        guard request.registry == registry.identity, source.profile == registry.manifest.sourceProfile else {
            return reject(.resourceMismatch, "Compiler registry/source profile does not match the request", 0..<0)
        }
        // Only the everyday registry and the original ordinary
        // registries without an atom contract can still be loaded.
        guard registry.isEverydaySource || registry.manifest.atomContractRevision == nil else {
            return reject(.resourceMismatch, "Compiler requires the everyday registry or an ordinary registry", 0..<0)
        }
        guard request.sources.definitions.isEmpty else {
            return reject(.unsupportedFeature, "Macro definitions are not supported here", 0..<0)
        }
        var parser: CompatibilityParser?
        do {
            try request.sources.validate(budgets: request.budgets)
            let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: request.budgets.tokens)
            let built = try CompatibilityParser(request: request, registry: registry, lexer: lexer,
                                              compilerRevision: producerRevision, fontRecipes: fontRecipes,
                                              textConstructionEnabled: true, expandMacros: true)
            parser = built
            return .compiled(try built.run())
        } catch let failure as TeXFailure {
            return reject(failure.code, failure.message, failure.range)
        } catch ContractError.limitExceeded(let budget) {
            return reject(.resourceExhausted, "Notation/source budget exhausted: " + budget, parser?.currentRange ?? 0..<0)
        } catch ContractError.invalid(let message) {
            return .rejected([.init(code: .invalidNotation, severity: .error, component: .notation,
                sourceProfile: source.profile, spans: [], message: message)])
        }
    }
}

struct FontRecipeKey: Hashable {
    let source: Data
    let alphabet: MathAlphabet?
    init(source: FontSourceAtom, alphabet: MathAlphabet?) throws {
        self.source = try InspectionEncoding.encode(source); self.alphabet = alphabet
    }
}

// Subset port of Parser.parseExpression/parseAtom/parseGroup and MacroExpander.scanArgument.
// The cursor and argument windows share a single token buffer. No front removal or
// source expansion copies. Parsing uses a flat request-owned continuation worklist.
final class CompatibilityParser {
    let request: CompileRequest
    let lexer: TeXLexer
    let tokenTape: TeXParserTokenTape
    let tokens: [TeXToken]
    /// Read-only compatibility view for existing parser inspection/tests.
    var spellings: [String] { tokenTape.spellings }
    // Swift String dictionary keys compare canonical equivalents. Authored input
    // admission is byte-exact: OHM SIGN must not become undeclared Greek Omega.
    let symbols: [[UInt8]: SymbolDeclaration]
    let commands: [String: CommandDeclaration]
    let compilerRevision: String
    let authoringSelection: AuthoringSelection?
    let featureSelection: FeatureSelection?
    let atomContractRevision: String?
    let registry: RegistrySnapshot
    let fontRecipes: [FontRecipeKey: FontAtomRecipe]
    /// Internal construction gate. No released compiler selection enables it.
    let textConstructionEnabled: Bool
    var alphabet: MathAlphabet?
    var builder: NotationBuilder
    var cursor = 0
    var expansionCount = 0
    var authoringMetadataCount = 0
    var authoringRuleCount = 0
    var pinnedDefinitions = Set<String>()
    var relationDefinitionKeys = Set<SourceKey>()
    var operatorNameBodyDepth = 0
    var remainingDefinitionBytes: Int
    var limit: Int
    var fences: [ParserFence] = []
    var environmentStack: [TableEnvironment] = []
    var featureContext: Bool { atomContractRevision == FeatureContract.revision }
    var authoringContext: Bool { atomContractRevision == AuthoringContract.revision || featureContext }
    var tableContext: Bool { atomContractRevision == TableContract.revision || authoringContext }
    var operatorContext: Bool { atomContractRevision == OperatorDelimiterContract.revision || tableContext }
    var currentRange: Range<Int> {
        cursor < limit ? tokens[cursor].range : eofOffset..<eofOffset
    }
    var eofOffset: Int { limit < tokens.count ? tokens[limit].range.lowerBound : lexer.bytes.count }

    init(request: CompileRequest, registry: RegistrySnapshot, lexer: TeXLexer, compilerRevision: String,
         fontRecipes: [FontRecipeKey: FontAtomRecipe], textConstructionEnabled: Bool = false,
         expandMacros: Bool = false) throws {
        self.request = request; self.lexer = lexer
        self.registry = registry; self.fontRecipes = fontRecipes
        self.textConstructionEnabled = textConstructionEnabled
        self.compilerRevision = compilerRevision
        self.authoringSelection = try? registry.authoringSelection()
        self.featureSelection = try? registry.featureSelection()
        self.atomContractRevision = [SymbolAtomContract.revision, FontStyleContract.revision, OperatorDelimiterContract.revision, TableContract.revision, AuthoringContract.revision, FeatureContract.revision].contains(registry.manifest.atomContractRevision ?? "")
            ? registry.manifest.atomContractRevision : nil
        self.remainingDefinitionBytes = request.budgets.sourceBytes
            - ([request.sources.primary] + request.sources.definitions).reduce(0) { $0 + $1.text.utf8.count }
        var symbols = Dictionary(uniqueKeysWithValues: registry.manifest.symbols.map { (Array($0.input.utf8), $0) })
        for symbol in KaTeXExtraSymbols.math where symbols[Array(symbol.input.utf8)] == nil {
            symbols[Array(symbol.input.utf8)] = symbol
        }
        let authored = try TeXParserTokenTape.scan(source: request.sources.primary, lexer: lexer)
        let maxExpand = request.maxExpand == .max ? nil : request.maxExpand
        let expansion = !expandMacros ? nil
            : try TeXExpansionStage.expansion(authored, source: request.sources.primary, budgets: request.budgets,
                                              maxExpand: maxExpand, globalGroup: request.globalGroup,
                                              optionMacros: Set(request.macros.keys))
        let tape = try expansion.map { expansion in try EquationTagStage.apply(KaTeXBuiltinMacroStage.expand(
                expansion.tape,
                budgets: request.budgets, display: request.mode == .display, macros: request.macros,
                trust: request.trust, errorColor: request.errorColor, maxExpand: maxExpand,
                expanded: expansion.expansions, family: { spelling in
                    switch symbols[Array(spelling.utf8)]?.atomClass {
                    case .binary: .binary
                    case .relation: .relation
                    default: nil
                    }
                }), display: request.mode == .display, budgets: request.budgets) } ?? authored
        self.tokenTape = tape; self.tokens = tape.tokens; self.limit = tape.tokens.count
        self.symbols = symbols
        self.commands = Dictionary(uniqueKeysWithValues: registry.manifest.commands.map { ($0.spelling, $0) })
        self.builder = .init(request: request)
    }

    func run() throws -> ValidatedNotationDocument {
        let root = try TeXParseMachine(self).run()
        return try builder.finalize(root: root, compilerRevision: compilerRevision, atomContractRevision: atomContractRevision)
    }

    func text(at index: Int) -> String { tokenTape.spellings[index] }
    /// Reuse this parser's exact authored lexer output; this does not activate macro parsing.
    func skipSpaces() { while cursor < limit && tokens[cursor].isSpace { cursor += 1 } }
    func checkDepth(_ depth: Int) throws {
        // Preserve the released semantic safety ceiling, including raw scans.
        guard depth <= min(request.budgets.depth, 128) else {
            throw failure(.resourceExhausted, "Parser nesting budget/safety ceiling (128) exhausted")
        }
    }
    func failure(_ code: Diagnostic.Code, _ message: String) -> TeXFailure {
        .init(code: code, message: message, range: currentRange)
    }
    /// The failure for a token that neither the parser nor the symbol tables
    /// know: KaTeX's "Undefined control sequence" for a command that KaTeX
    /// does not define either, otherwise the command or character by name.
    func unknownInput(_ spelling: String, mode: String) -> TeXFailure {
        if spelling.count > 1, spelling.hasPrefix("\\") {
            guard KaTeX0191DefinedControls.contains(spelling) else {
                return failure(.invalidSyntax, "Undefined control sequence: " + spelling)
            }
            return failure(.unsupportedFeature, spelling + " is not supported in " + mode + " mode")
        }
        let codes = spelling.unicodeScalars.map { "U+" + String($0.value, radix: 16, uppercase: true).leftPadded(to: 4) }
        return failure(.unsupportedFeature, "Unsupported character in " + mode + " mode: " + spelling + " (" + codes.joined(separator: " ") + ")")
    }
    func span(of id: NodeID) -> SourceSpan { builder.nodes[Int(id.rawValue)].origin.spans[0] }
    func append(_ kind: NotationKind, _ range: Range<Int>, recipe: String? = nil) throws -> NodeID {
        try builder.append(kind, origin: .init(spans: [request.sources.primary.span(range)], recipeID: recipe))
    }

    // A font's normalizeArgument strips only the scanned outer group. Authored
    // groups inside it remain real ordinary-atom barriers. No orphan nodes arise.
    func prepareArgumentWindow(optional: Bool, depth: Int) throws -> TeXArgumentWindow {
        try checkDepth(depth)
        skipSpaces()
        guard cursor < limit else { throw failure(.invalidSyntax, "Missing math argument") }
        let start = cursor
        let first = text(at: start)
        var bodyStart = start
        var bodyEnd = start + 1
        var after = bodyEnd
        if optional || first == "{" {
            let terminator = optional ? "]" : "}"
            bodyStart += 1
            var index = bodyStart
            var nesting = 0
            while index < limit {
                let value = text(at: index)
                if nesting == 0 && value == terminator { break }
                if value == "{" {
                    nesting += 1
                    try checkDepth(depth + nesting)
                } else if value == "}" {
                    nesting -= 1
                    guard nesting >= 0 else {
                        throw TeXFailure(code: .invalidSyntax, message: "Extra closing brace in argument", range: tokens[index].range)
                    }
                }
                index += 1
            }
            guard index < limit else { throw failure(.invalidSyntax, "Unterminated math argument; expected " + terminator) }
            bodyEnd = index
            after = index + 1
            // consumeArg strips enclosing braces in a delimited optional argument too.
            if optional && bodyStart < bodyEnd && text(at: bodyStart) == "{" && text(at: bodyEnd - 1) == "}" {
                bodyStart += 1; bodyEnd -= 1
            }
        } else if first == "}" {
            throw failure(.invalidSyntax, "Extra closing brace in argument")
        }
        let outerLimit = limit
        let argumentRange = tokens[start].range.lowerBound..<tokens[after - 1].range.upperBound
        cursor = bodyStart; limit = bodyEnd
        return .init(outerLimit: outerLimit, after: after, range: argumentRange)
    }

    func binrelClass(_ body: NodeID) -> AtomClass {
        var first = builder.nodes[Int(body.rawValue)]
        if first.fontScope == nil, first.mathStyle == nil, first.atomClassOverride == nil,
           case .row(let children) = first.kind, let id = children.first { first = builder.nodes[Int(id.rawValue)] }
        if case .atom(_, _, let atomClass, _) = first.kind, atomClass == .binary || atomClass == .relation { return atomClass }
        return .ordinary
    }
}

final class FontRecipeIndexCache: @unchecked Sendable {
    static let shared = FontRecipeIndexCache()
    private let lock = NSLock()
    private var indexes: [RegistryIdentity: (recipeIDs: [String], index: [FontRecipeKey: FontAtomRecipe])] = [:]

    /// Keyed by registry; the recipe list is compared too, which is cheap when
    /// it comes from the same manifest.
    func index(registry: RegistryIdentity, recipeIDs: [String]) -> [FontRecipeKey: FontAtomRecipe] {
        lock.lock()
        if let entry = indexes[registry], entry.recipeIDs == recipeIDs { lock.unlock(); return entry.index }
        lock.unlock()
        let index = TeXCompiler.fontRecipeIndex(selection: Set(recipeIDs))
        lock.lock(); indexes[registry] = (recipeIDs, index); lock.unlock()
        return index
    }
}

private extension String {
    func leftPadded(to width: Int) -> String { String(repeating: "0", count: max(0, width - count)) + self }
}
