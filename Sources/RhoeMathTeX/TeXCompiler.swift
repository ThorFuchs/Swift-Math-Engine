// KaTeX-derived port portions: see the MIT notice in TeXLexer.swift.
import Foundation
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathNotation

/// The released first-slice compatibility subset, with isolated state per call.
/// No author macro or package loader is installed. Registry capability declarations
/// are not treated as proof that an algorithm has been implemented.
public struct TeXCompiler: CompatibilityCompiling, TextCompiling {
    /// Frozen legacy contexts keep their producer and serialized output contract.
    public static let revision = "W01.B.TeX.v2"
    public static let greekRevision = "W07.B.TeX.greek.v2"
    public static let symbolsRevision = "W08.B.TeX.symbols.v1"
    public static let fontStyleRevision = "W09.B.TeX.fontstyle.v1"
    public static let operatorDelimiterRevision = "W10.B.TeX.opdelim.v1"
    public static let tablesRevision = "W13.B.TeX.tables.v1"
    public static let tablesStretchRevision = "W13.B.TeX.tables.v2"
    public static let authoringRevision = "W14.B.TeX.authoring.v1"
    public static let authoringStretchRevision = "W14.B.TeX.authoring.v2"
    public static let featuresRevision = "W16.B.TeX.features.v1"
    public static let featuresDotlessRevision = "W16.B.TeX.features-dotless.v1"
    public static let featuresStretchDotlessRevision = "W18.B.TeX.features-stretch.v1"
    public static let featuresDisplayDotlessRevision = "W18.B.TeX.features-display.v1"
    public static let featuresStretchDotlessV2Revision = "W18.B.TeX.features-stretch.v2"
    public static let featuresDisplayDotlessV2Revision = "W18.B.TeX.features-display.v2"
    public static let featuresConvergenceRevision = "W19.B.TeX.features-display.v1"
    public let registry: RegistrySnapshot
    let fontRecipes: [FontRecipeKey: FontAtomRecipe]
    public var producerRevision: String {
        if registry.isW24EverydaySource { return W24Contract.compilerProducer }
        if registry.isW23RawDataLiteral { return RawDataContract.compilerProducer }
        if registry.isW23CommonSource { return W23Contract.compilerProducer }
        return switch registry.manifest.atomContractRevision {
        case FeatureContract.revision:
            registry.identity == (try? RegistrySnapshot.featuresConvergenceDotlessIdentity) ? Self.featuresConvergenceRevision
                : registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) ? Self.featuresDisplayDotlessV2Revision
                : registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity) ? Self.featuresStretchDotlessV2Revision
                : registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessIdentity) ? Self.featuresDisplayDotlessRevision
                : registry.identity == (try? RegistrySnapshot.featuresStretchDotlessIdentity) ? Self.featuresStretchDotlessRevision
                : registry.identity == (try? RegistrySnapshot.featuresPrimaryDotlessIdentity) ? Self.featuresDotlessRevision : Self.featuresRevision
        case AuthoringContract.revision:
            registry.identity == (try? RegistrySnapshot.authoringStretchIdentity) ? Self.authoringStretchRevision : Self.authoringRevision
        case TableContract.revision:
            registry.identity == (try? RegistrySnapshot.tablesStretchIdentity) ? Self.tablesStretchRevision : Self.tablesRevision
        case OperatorDelimiterContract.revision: Self.operatorDelimiterRevision
        case FontStyleContract.revision: Self.fontStyleRevision
        case SymbolAtomContract.revision: Self.symbolsRevision
        case GreekAtomContract.revision: Self.greekRevision
        default: Self.revision
        }
    }

    public init(registry: RegistrySnapshot) {
        self.registry = registry
        let selection = Set(registry.manifest.fontStyle?.recipeIDs ?? [])
        var index: [FontRecipeKey: FontAtomRecipe] = [:]
        var ambiguous = Set<FontRecipeKey>()
        for recipe in FontStyleContract.recipes where selection.contains(recipe.id) {
            guard let key = try? FontRecipeKey(source: recipe.source, alphabet: recipe.requestedAlphabet) else { continue }
            if index.updateValue(recipe, forKey: key) != nil { ambiguous.insert(key) }
        }
        // A duplicate resolution key cannot silently choose a recipe by table order.
        for key in ambiguous { index.removeValue(forKey: key) }
        self.fontRecipes = index
    }
    public init() throws { self.init(registry: try .firstSlice()) }

    public func compile(_ request: CompileRequest) throws -> CompileOutcome {
        let source = request.sources.primary
        func reject(_ code: Diagnostic.Code, _ message: String, _ range: Range<Int>) -> CompileOutcome {
            .rejected([.init(code: code, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: [.init(source: source.key, start: range.lowerBound, end: range.upperBound)], message: message)])
        }
        guard request.registry == registry.identity, source.profile == registry.manifest.sourceProfile else {
            return reject(.resourceMismatch, "Compiler registry/source profile does not match the request", 0..<0)
        }
        if registry.manifest.atomContractRevision == TableContract.revision,
           registry.identity != (try? RegistrySnapshot.tablesPrimaryIdentity),
           registry.identity != (try? RegistrySnapshot.tablesStretchIdentity) {
            return reject(.resourceMismatch, "Table compiler requires the exact primary table selection", 0..<0)
        }
        guard request.sources.definitions.isEmpty else {
            return reject(.unsupportedFeature, "Author macro-definition sources are not admitted by this slice", 0..<0)
        }
        if registry.manifest.atomContractRevision == AuthoringContract.revision {
            let primary = registry.identity == (try? RegistrySnapshot.authoringPrimaryIdentity) && registry.manifest.authoring?.tier == .primary
            let stretch = registry.identity == (try? RegistrySnapshot.authoringStretchIdentity) && registry.manifest.authoring?.tier == .stretch
            guard registry.manifest.schemaVersion == AuthoringContract.schemaVersion, primary || stretch else {
                return reject(.resourceMismatch, "Authoring compiler requires an exact released authoring selection", 0..<0)
            }
        }
        if registry.manifest.atomContractRevision == FeatureContract.revision {
            let primary = registry.identity == (try? RegistrySnapshot.featuresPrimaryIdentity)
                && registry.manifest.featureFamily?.tier == .primary
            let stretch = registry.identity == (try? RegistrySnapshot.featuresStretchIdentity)
                && registry.manifest.featureFamily?.tier == .stretch
            let dotless = registry.identity == (try? RegistrySnapshot.featuresPrimaryDotlessIdentity)
                && registry.manifest.featureFamily?.tier == .primary
            let stretchDotless = registry.identity == (try? RegistrySnapshot.featuresStretchDotlessIdentity)
                && registry.manifest.featureFamily?.tier == .stretch
            let displayDotless = registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessIdentity)
                && registry.manifest.featureFamily?.tier == .stretch
            let stretchDotlessV2 = registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity)
                && registry.manifest.featureFamily?.tier == .stretch
            let displayDotlessV2 = registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity)
                && registry.manifest.featureFamily?.tier == .stretch
            let convergence = registry.identity == (try? RegistrySnapshot.featuresConvergenceDotlessIdentity)
                && registry.manifest.featureFamily?.tier == .stretch
            let common = (registry.isW23SourceSelection || registry.isW24EverydaySource)
                && registry.manifest.featureFamily?.tier == .stretch
            guard (common || (registry.manifest.schemaVersion == FeatureContract.schemaVersion
                  && (convergence || primary || stretch || dotless || stretchDotless || displayDotless || stretchDotlessV2 || displayDotlessV2))),
                  (try? registry.featureSelection()) != nil else {
                return reject(.resourceMismatch, "Feature compiler requires an exact released feature selection", 0..<0)
            }
        }
        var parser: CompatibilityParser?
        do {
            try request.sources.validate(budgets: request.budgets)
            let lexer = TeXLexer(bytes: Array(source.text.utf8), tokenBudget: request.budgets.tokens)
            parser = try CompatibilityParser(request: request, registry: registry, lexer: lexer,
                                              compilerRevision: producerRevision, fontRecipes: fontRecipes)
            return .compiled(try parser!.run())
        } catch let failure as TeXFailure {
            return reject(failure.code, failure.message, failure.range)
        } catch ContractError.limitExceeded(let budget) {
            return reject(.resourceExhausted, "Notation/source budget exhausted: " + budget, parser?.currentRange ?? 0..<0)
        } catch ContractError.invalid(let message) {
            return .rejected([.init(code: .invalidNotation, severity: .error, backend: .notation,
                sourceProfile: source.profile, spans: [], message: message)])
        }
    }

    /// Explicit text source entry. This bounded selection does not enable user
    /// macro definitions, native layout, or any historical source profile.
    public func compileText(_ request: TextCompileRequest) throws -> TextCompileOutcome {
        let compile = request.compile, source = compile.sources.primary
        func reject(_ code: Diagnostic.Code, _ message: String, _ range: Range<Int>) -> TextCompileOutcome {
            .rejected([.init(code: code, severity: .error, backend: .source, sourceProfile: source.profile,
                spans: [.init(source: source.key, start: range.lowerBound, end: range.upperBound)], message: message)])
        }
        guard registry.isW24EverydaySource, compile.registry == registry.identity else {
            return reject(.resourceMismatch, "Text compilation requires the exact W24 base registry", 0..<0)
        }
        var parser: CompatibilityParser?
        do {
            try compile.sources.validate(budgets: compile.budgets)
            parser = try CompatibilityParser(request: compile, registry: registry,
                lexer: .init(bytes: Array(source.text.utf8), tokenBudget: compile.budgets.tokens),
                compilerRevision: request.selection.compilerProducer, fontRecipes: fontRecipes,
                textConstructionEnabled: true)
            let root = try TeXParseMachine(parser!).run()
            let draft = try parser!.builder.draft(root: root, compilerRevision: request.selection.compilerProducer,
                                                 atomContractRevision: parser!.atomContractRevision)
            return .compiled(try AuthenticatedTextCompilation(request: request, draft: draft))
        } catch let failure as TeXFailure {
            return reject(failure.code, failure.message, failure.range)
        } catch ContractError.limitExceeded(let budget) {
            return reject(.resourceExhausted, "Text/source budget exhausted: " + budget, parser?.currentRange ?? 0..<0)
        } catch ContractError.invalid(let message) {
            return .rejected([.init(code: .invalidNotation, severity: .error, backend: .notation,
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
/// Non-Codable inspection of one internal parse-machine pilot. This never
/// confers validated-notation or backend authority.
struct MacroPilotSymbolBinding {
    let node: NodeID
    let tokenID: UInt32
    let spelling: String
}
struct MacroPilotDotsBinding {
    let node: NodeID
    let invocationID: UInt32
    let futureID: UInt32?
}
struct MacroPilotTextLeafBinding { let node: NodeID; let tokenID: UInt32 }
struct MacroPilotTextScopeBinding { let node: NodeID; let commandID, openingID, closingID: UInt32 }
struct MacroPilotInspection {
    let draft: NotationDraft
    let trace: TextMacroFrontendState.TokenTrace
    let symbolBindings: [MacroPilotSymbolBinding]
}

final class CompatibilityParser {
    let request: CompileRequest
    let lexer: TeXLexer
    let tokenTape: TeXParserTokenTape
    private var ownedMacroCursor: TextMacroParserCursor?
    private var macroPilotStarted = false
    private(set) var macroScriptsEnabled = false
    private(set) var macroStructuresEnabled = false
    private(set) var macroExtendedStructuresEnabled = false
    private(set) var macroDefinitionsEnabled = false
    private(set) var macroExpandedDefinitionsEnabled = false
    private(set) var macroBuiltinControlsEnabled = false
    private(set) var macroBracePilotEnabled = false
    private(set) var macroAccentPilotEnabled = false
    private(set) var macroOperatorPilotEnabled = false
    private(set) var macroFencePilotEnabled = false
    var macroFenceStack: [(owner: NodeID, argumentDepth: Int)] = []
    private(set) var macroMatrixPilotEnabled = false
    private(set) var macroLimitControlsEnabled = false
    private(set) var macroExpandedStructuralEnabled = false
    var macroMatrixStack: [Int] = []
    var macroEquationContexts: [MacroEquationContext] = []
    var nextEquationNumber: Int?
    private var generatedEquationAtoms: [(NodeID, String, UInt32)] = []
    private var equationBindings: [(node: NodeID, beginID: UInt32, name: String, context: MacroEquationContext)] = []
    func recordEquationBinding(node: NodeID, beginID: UInt32, name: String, context: MacroEquationContext) {
        equationBindings.append((node, beginID, name, context))
    }
    func appendEquationAtom(_ character: String, from token: TextMacroParserCursor.Token, input: TextMacroParserCursor) throws -> NodeID {
        guard character.utf8.count == 1, character.utf8.allSatisfy({ (48...57).contains($0) || $0 == 40 || $0 == 41 }) else {
            throw ContractError.invalid("Invalid equation-label glyph")
        }
        let spans = macroPilotSpans(token.location)
        guard !spans.isEmpty else { throw ContractError.invalid("Missing equation-label source") }
        try input.chargeRetainedSpans(spans.count + 1)
        let node = try builder.append(.atom(text: character, role: .text, atomClass: .ordinary, variant: .normal),
            origin: .init(spans: spans, recipeID: "macro-equation-label-glyph"),
            textIntent: .equationTagLeaf(contributors: spans, logicalText: character))
        generatedEquationAtoms.append((node, character, token.id))
        return node
    }
    func reserveEquationNumber() throws -> Int {
        let value = nextEquationNumber ?? request.startingEquationNumber ?? 1
        let (next, overflow) = value.addingReportingOverflow(1)
        guard !overflow else { throw ContractError.limitExceeded("Equation-number counter") }
        nextEquationNumber = next
        return value
    }
    private(set) var macroCenteredDotsPilotEnabled = false
    private(set) var macroAuthoredTextPilotEnabled = false
    private var macroSymbolBindings: [MacroPilotSymbolBinding] = []
    private var macroDotsBindings: [MacroPilotDotsBinding] = []
    private var macroTextLeafBindings: [MacroPilotTextLeafBinding] = []
    private var macroTextScopeBindings: [MacroPilotTextScopeBinding] = []
    private var macroFractionMetadata: [NodeID: [UInt32]] = [:]
    private(set) var macroTransientNodes = Set<NodeID>()
    private(set) var macroFractionDelimiterRoots: [NodeID: [NodeID]] = [:]
    func recordTransientMathNodes(from start: Int) throws {
        guard start >= 0, start <= builder.nodes.count else { throw ContractError.invalid("Invalid transient argument checkpoint") }
        for node in builder.nodes[start...] { macroTransientNodes.insert(node.id) }
    }
    func recordFractionDelimiterRoots(owner: NodeID, roots: [NodeID]) throws {
        guard roots.count == 2, macroFractionDelimiterRoots.updateValue(roots, forKey: owner) == nil,
              roots.allSatisfy({ macroTransientNodes.contains($0) }) else { throw ContractError.invalid("Invalid fraction metadata ownership") }
    }
    var activeMacroCursor: TextMacroParserCursor? { macroPilotStarted ? ownedMacroCursor : nil }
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
    var rawMetadataBytes = 0
    var rawMetadataSpansAndPairs = 0
    var authoringMetadataCount = 0
    var authoringRuleCount = 0
    var pinnedDefinitions = Set<String>()
    var relationDefinitionKeys = Set<SourceKey>()
    var operatorNameBodyDepth = 0
    var remainingDefinitionBytes: Int
    var limit: Int
    var fences: [ParserFence] = []
    var environmentStack: [TableEnvironment] = []
    // Only the explicit W19 context uses this per-call semantic-no-op ledger.
    // Every nested table (including substack) establishes its actual owner.
    var ignoredDisplayBreakOwners: [(environment: TableEnvironment, records: [IgnoredDisplayBreak])] = []
    var convergenceContext: Bool {
        featureContext && registry.identity == (try? RegistrySnapshot.featuresConvergenceDotlessIdentity)
    }
    var featureContext: Bool { atomContractRevision == FeatureContract.revision }
    var rawDataContext: Bool { registry.isW23RawDataLiteral }
    var compatibilityStretchContext: Bool {
        featureContext && (registry.identity == (try? RegistrySnapshot.featuresStretchDotlessIdentity)
            || compatibilitySourceV2Context || compatibilityDisplayContext)
    }
    var compatibilitySourceV2Context: Bool {
        featureContext && (registry.identity == (try? RegistrySnapshot.featuresStretchDotlessV2Identity)
            || registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) || convergenceContext
            || registry.isW23SourceSelection || registry.isW24EverydaySource)
    }
    var compatibilityDisplayContext: Bool {
        featureContext && (registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessIdentity)
            || registry.identity == (try? RegistrySnapshot.featuresDisplayDotlessV2Identity) || convergenceContext
            || registry.isW23SourceSelection || registry.isW24EverydaySource)
    }
    var authoringContext: Bool { atomContractRevision == AuthoringContract.revision || featureContext }
    var tableContext: Bool { atomContractRevision == TableContract.revision || authoringContext }
    var operatorContext: Bool { atomContractRevision == OperatorDelimiterContract.revision || tableContext }
    var stretchTableContext: Bool {
        authoringContext || (atomContractRevision == TableContract.revision && registry.identity == (try? RegistrySnapshot.tablesStretchIdentity))
    }
    var currentRange: Range<Int> {
        cursor < limit ? tokens[cursor].range : eofOffset..<eofOffset
    }
    var eofOffset: Int { limit < tokens.count ? tokens[limit].range.lowerBound : lexer.bytes.count }

    init(request: CompileRequest, registry: RegistrySnapshot, lexer: TeXLexer, compilerRevision: String,
         fontRecipes: [FontRecipeKey: FontAtomRecipe], textConstructionEnabled: Bool = false) throws {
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
        let tape = try TeXParserTokenTape.scan(source: request.sources.primary, lexer: lexer,
            mode: registry.isW23RawDataLiteral ? .rawDataLiteral : .ordinary,
            maximumDepth: min(request.budgets.depth, 128))
        self.tokenTape = tape; self.tokens = tape.tokens; self.limit = tape.tokens.count
        self.symbols = Dictionary(uniqueKeysWithValues: registry.manifest.symbols.map { (Array($0.input.utf8), $0) })
        self.commands = Dictionary(uniqueKeysWithValues: registry.manifest.commands.map { ($0.spelling, $0) })
        self.builder = .init(request: request, allowGeneratedRelation: compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)
    }

    func run() throws -> ValidatedNotationDocument {
        guard !macroPilotStarted else { throw ContractError.invalid("Macro pilot cannot issue legacy notation") }
        let root = try TeXParseMachine(self).run()
        return try builder.finalize(root: root, compilerRevision: compilerRevision, atomContractRevision: atomContractRevision)
    }

    /// Single-parser, finite symbol pilot. Its draft and trace are inspection
    /// only: no public compiler selection or output backend accepts them.
    func runMacroPilot(scriptsEnabled: Bool = false, structuresEnabled: Bool = false, extendedStructuresEnabled: Bool = false, definitionsEnabled: Bool = false, expandedDefinitionsEnabled: Bool = false, builtinControlsEnabled: Bool = false, bracePilotEnabled: Bool = false, accentPilotEnabled: Bool = false, operatorPilotEnabled: Bool = false, fencePilotEnabled: Bool = false, matrixPilotEnabled: Bool = false, limitControlsEnabled: Bool = false, expandedStructuralEnabled: Bool = false, centeredDotsPilotEnabled: Bool = false, authoredTextPilotEnabled: Bool = false) throws -> MacroPilotInspection {
        guard !macroPilotStarted, builder.nodes.isEmpty else { throw ContractError.invalid("Macro pilot is single-use") }
        guard !bracePilotEnabled || (scriptsEnabled && structuresEnabled && extendedStructuresEnabled) else {
            throw ContractError.invalid("Brace pilot requires the selected script and extended-argument frames")
        }
        guard !authoredTextPilotEnabled || extendedStructuresEnabled else {
            throw ContractError.invalid("Authored text pilot requires the selected argument-boundary frames")
        }
        guard !accentPilotEnabled || extendedStructuresEnabled else {
            throw ContractError.invalid("Accent pilot requires the selected argument-boundary frames")
        }
        guard !matrixPilotEnabled || extendedStructuresEnabled else {
            throw ContractError.invalid("Matrix pilot requires scoped argument boundaries")
        }
        let input = try makeMacroCursor(builtinControls: builtinControlsEnabled)
        macroPilotStarted = true
        macroScriptsEnabled = scriptsEnabled
        macroStructuresEnabled = structuresEnabled
        macroExtendedStructuresEnabled = extendedStructuresEnabled
        macroDefinitionsEnabled = definitionsEnabled
        macroExpandedDefinitionsEnabled = expandedDefinitionsEnabled
        macroBuiltinControlsEnabled = builtinControlsEnabled
        macroBracePilotEnabled = bracePilotEnabled
        macroAccentPilotEnabled = accentPilotEnabled
        macroOperatorPilotEnabled = operatorPilotEnabled
        macroFencePilotEnabled = fencePilotEnabled
        macroMatrixPilotEnabled = matrixPilotEnabled
        macroLimitControlsEnabled = limitControlsEnabled
        macroExpandedStructuralEnabled = expandedStructuralEnabled
        macroCenteredDotsPilotEnabled = centeredDotsPilotEnabled
        macroAuthoredTextPilotEnabled = authoredTextPilotEnabled
        let root = try TeXParseMachine(self).run()
        try validateMacroPilotBindings(input: input)
        let trace = try input.completedTrace()
        try validateMacroLifecycle(trace.lifecycle, trace: trace, input: input)
        // Validate every temporary tree as real authenticated notation before
        // excluding it from the rendered root. Nested metadata roots are
        // validated independently and retain their actual node identities.
        var covered = Set<NodeID>()
        for roots in macroFractionDelimiterRoots.values {
            for temporaryRoot in roots {
                var pending = [temporaryRoot], tree = Set<NodeID>()
                while let id = pending.popLast() {
                    guard macroTransientNodes.contains(id), Int(id.rawValue) < builder.nodes.count,
                          tree.insert(id).inserted else { throw ContractError.invalid("Invalid temporary argument tree") }
                    try input.chargeRetainedSpans(1)
                    pending += builder.nodes[Int(id.rawValue)].kind.children
                }
                covered.formUnion(tree)
                let temporaryDraft = NotationDraft(sources: request.sources, registry: request.registry, mode: request.mode,
                    producer: .compatibilityCompiler(revision: compilerRevision), root: temporaryRoot,
                    nodes: tree.sorted { $0.rawValue < $1.rawValue }.map { builder.nodes[Int($0.rawValue)] }, atomContractRevision: atomContractRevision)
                _ = try ValidatedNotationDocument(temporaryDraft, budgets: request.budgets, authenticatedText: true, authenticatedMacro: true)
            }
        }
        guard covered == macroTransientNodes else { throw ContractError.invalid("Unowned temporary argument nodes") }
        let full = try builder.draft(root: root, compilerRevision: MacroPilotContract.inspectionProducer,
                                     atomContractRevision: atomContractRevision)
        guard !macroTransientNodes.contains(root), full.nodes.filter({ !macroTransientNodes.contains($0.id) }).allSatisfy({ node in
            node.kind.children.allSatisfy { !macroTransientNodes.contains($0) }
        }) else { throw ContractError.invalid("Transient metadata escaped into rendered notation") }
        let draft = NotationDraft(sources: full.sources, registry: full.registry, mode: full.mode, producer: full.producer,
            root: root, nodes: full.nodes.filter { !macroTransientNodes.contains($0.id) }, atomContractRevision: full.atomContractRevision)
        return .init(draft: draft, trace: trace, symbolBindings: macroSymbolBindings)
    }

    /// Classify the live parsed math argument; the result is checked again
    /// during the completed lifecycle audit. A non-atom is not a delimiter.
    func macroFractionDelimiter(_ root: NodeID, cls: AtomClass, input: TextMacroParserCursor) throws -> String? {
        guard Int(root.rawValue) < builder.nodes.count else { return nil }
        // TeXSequenceFrame already normalizes a one-item scanned argument;
        // an authored inner group remains a group and is not a delimiter atom.
        let node = builder.nodes[Int(root.rawValue)]
        guard case .atom(_, _, let atomClass, _) = node.kind, atomClass == cls,
              node.delimiterIntent == nil else { return nil }
        // Charge the actual finite search; requests that do not use fraction
        // metadata retain their previous token budget accounting.
        try input.chargeRetainedSpans(macroSymbolBindings.count)
        guard let binding = macroSymbolBindings.first(where: { $0.node == node.id }),
              let symbol = registry.symbol(for: binding.spelling), symbol.atomClass == cls else { return nil }
        let selected = Set(registry.manifest.operatorDelimiter?.delimiterIDs ?? [])
        guard let result = OperatorDelimiterContract.delimiters.first(where: { selected.contains($0.id) && $0.input == binding.spelling }) else {
            throw ContractError.invalid("Generalized fraction delimiter is outside the selected delimiter inventory")
        }
        return result.id
    }

    func recordMacroPilotSymbol(_ node: NodeID, tokenID: UInt32, spelling: String, input: TextMacroParserCursor) throws {
        guard activeMacroCursor === input else { return } // direct seam inspection is not a parse
        try input.chargeRetainedSpans(1)
        try input.bindConsumedSymbol(node: node, tokenID: tokenID)
        macroSymbolBindings.append(.init(node: node, tokenID: tokenID, spelling: spelling))
    }

    /// Structural check of the actual single-parser trace. This does not
    /// replay the macro grammar or confer backend authority.
    func validateMacroLifecycle(_ events: [TextMacroFrontendState.TokenTrace.LifecycleEvent],
                                trace: TextMacroFrontendState.TokenTrace,
                                input: TextMacroParserCursor) throws {
        guard activeMacroCursor === input else { throw ContractError.invalid("Foreign macro cursor") }
        do {
            try validateMacroLifecycleContents(events, trace: trace, input: input)
        } catch {
            input.invalidate()
            throw error
        }
    }

    private func validateMacroLifecycleContents(_ events: [TextMacroFrontendState.TokenTrace.LifecycleEvent],
                                                 trace: TextMacroFrontendState.TokenTrace,
                                                 input: TextMacroParserCursor) throws {
        try input.verifyCompletedTrace(trace)
        guard events == trace.lifecycle else { throw ContractError.invalid("Macro events differ from the actual request trace") }
        enum CurrentColorAudit { case color(RhoeMathModel.PresentationIntent), nonString }
        var currentColor: CurrentColorAudit?
        var colorScopes: [CurrentColorAudit?] = []
        var scopes: [UInt32] = []
        var scopeClosers: [UInt32: String] = [:]
        var scopeOpeners: [UInt32: UInt32] = [:], groupedScopeClosers: [UInt32: UInt32] = [:]
        var nextScope: UInt32 = 0
        var definitionCount = 0, expansionCount = 0, symbolCount = 0, dotsCount = 0, textLeafCount = 0, textScopeCount = 0, textMathCount = 0
        var colorNodes = Set<NodeID>(), scriptNodes = Set<NodeID>(), structureNodes = Set<NodeID>(), fontNodes = Set<NodeID>(), decorationNodes = Set<NodeID>(), dotsNodes = Set<NodeID>(), operatorNodes = Set<NodeID>(), delimiterNodes = Set<NodeID>(), fenceNodes = Set<NodeID>(), matrixNodes = Set<NodeID>()
        var namedOperatorOrigins: [NodeID: [SourceSpan]] = [:]
        var stackedNodes = Set<NodeID>(), arrowNodes = Set<NodeID>(), textMathNodes = Set<NodeID>()
        var spaceNodes = Set<NodeID>(), relationNodes = Set<NodeID>()
        var matrixFenceNodes = Set<NodeID>(), matrixDelimiterNodes = Set<NodeID>()
        var arrayPreambleNodes = Set<NodeID>(), tableOptionNodes = Set<NodeID>(), tableRuleNodes = Set<NodeID>(), alignmentPrefixNodes = Set<NodeID>()
        var standaloneSuppressions = Set<NodeID>()
        var tableNamespaces = Set<UInt32>()
        var tableStretchReads: [UInt32: TableStretch] = [:]
        var limitCounts: [NodeID: Int] = [:], tableDistanceCounts: [NodeID: Int] = [:]
        var capturedTokens: [UInt32: TextMacroFrontendState.TokenTrace.Generated] = [:]
        for generated in trace.generated {
            if case .capturedToken = generated.origin {
                try input.chargeRetainedSpans(1)
                guard capturedTokens.updateValue(generated, forKey: generated.id) == nil else { throw ContractError.invalid("Duplicate captured token") }
            }
        }
        for (eventIndex, event) in events.enumerated() {
            try input.chargeRetainedSpans(1) // bounded validation work
            switch event {
            case .enterScope(let id, let parent, let opening):
                guard id == nextScope, parent == scopes.last, nextScope < UInt32.max else {
                    throw ContractError.invalid("Invalid macro scope entry")
                }
                let closer: String
                if let opening {
                    let token = try input.inspectConsumedToken(id: opening)
                    if token.spelling.utf8.elementsEqual("{".utf8) { closer = "}" }
                    else if macroExtendedStructuresEnabled && token.spelling.utf8.elementsEqual("[".utf8) { closer = "]" }
                    else { throw ContractError.invalid("Invalid scope opening token") }
                    if compilerRevision == MacroCompilationContract.sharedV4CompilerProducer || compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)))))) {
                        try input.chargeRetainedSpans(1)
                        scopeOpeners[id] = opening
                    }
                } else {
                    guard macroExtendedStructuresEnabled else { throw ContractError.invalid("Undelimited macro scope is not selected") }
                    closer = ""
                }
                try input.chargeRetainedSpans(macroExtendedStructuresEnabled ? 2 : 1)
                if macroExtendedStructuresEnabled { scopeClosers[id] = closer }
                colorScopes.append(currentColor)
                scopes.append(id); nextScope += 1
            case .leaveScope(let id, let closing):
                guard scopes.last == id else { throw ContractError.invalid("Invalid macro scope exit") }
                if let expected = groupedScopeClosers.removeValue(forKey: id), closing != expected {
                    throw ContractError.invalid("Grouped delimiter scope closed by a different token")
                }
                scopeOpeners.removeValue(forKey: id)
                let closer: String
                if macroExtendedStructuresEnabled {
                    guard let expected = scopeClosers.removeValue(forKey: id) else { throw ContractError.invalid("Missing scope closer") }
                    closer = expected
                } else { closer = "}" }
                if closer.isEmpty { guard closing == nil else { throw ContractError.invalid("Unexpected scope closing token") } }
                else {
                    guard let closing else { throw ContractError.invalid("Missing scope closing token") }
                    let token = try input.inspectConsumedToken(id: closing)
                    guard token.spelling.utf8.elementsEqual(closer.utf8) else { throw ContractError.invalid("Invalid scope closing token") }
                }
                scopes.removeLast()
                guard !colorScopes.isEmpty else { throw ContractError.invalid("Missing current-color scope") }
                currentColor = colorScopes.removeLast()
            case .definition(let id, let primitiveID, let scope, let global):
                guard Int(id) == definitionCount, definitionCount < trace.definitions.count,
                      scope == scopes.last, trace.definitions[definitionCount].primitiveTokenID == primitiveID else {
                    throw ContractError.invalid("Invalid ordered macro definition")
                }
                let primitive = try input.inspectConsumedToken(id: primitiveID)
                let expected = global ? ["\\gdef"] + (macroDefinitionsEnabled ? ["\\xdef"] : [])
                    : ["\\def"] + (macroDefinitionsEnabled ? ["\\edef", "\\newcommand", "\\renewcommand", "\\providecommand"] : [])
                guard expected.contains(where: { primitive.spelling.utf8.elementsEqual($0.utf8) }) else { throw ContractError.invalid("Invalid definition primitive") }
                let definitionName = try input.inspectConsumedToken(id: trace.definitions[definitionCount].scanned.nameID)
                if definitionName.spelling == "\\current@color" {
                    currentColor = .nonString
                    if global { for index in colorScopes.indices { colorScopes[index] = .nonString } }
                }
                definitionCount += 1
            case .ignoredProvide(let primitiveID, let nameID, let declaration, let arityIDs, let body, let scope):
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, try input.inspectConsumedToken(id: primitiveID).spelling == "\\providecommand",
                      declaration.argumentIDs == [nameID] else {
                    throw ContractError.invalid("Ignored command lost its actual declaration")
                }
                for argument in [declaration, body] {
                    for ids in [argument.skippedSpaceIDs, argument.argumentIDs, argument.removedOuterBraceIDs, argument.delimiterIDs] {
                        try input.chargeRetainedSpans(ids.count)
                        for id in ids { _ = try input.inspectConsumedToken(id: id) }
                    }
                }
                try input.chargeRetainedSpans(arityIDs.count)
                for id in arityIDs { _ = try input.inspectConsumedToken(id: id) }
            case .aliasAssignment(let commandID, let prefixID, let targetID, let sourceID, let middleID, let syntaxIDs, let definitionID, let scope, let global):
                let command = try input.inspectConsumedToken(id: commandID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, Int(definitionID) < definitionCount,
                      ["\\let", "\\futurelet"].contains(command.spelling),
                      (command.spelling == "\\futurelet") == (middleID != nil),
                      global == (prefixID != nil) else { throw ContractError.invalid("Invalid alias assignment lifecycle") }
                if let prefixID { guard try input.inspectConsumedToken(id: prefixID).spelling == "\\global" else { throw ContractError.invalid("Invalid global alias prefix") } }
                for id in [targetID, sourceID] + syntaxIDs + (middleID.map { [$0] } ?? []) { _ = try input.inspectConsumedToken(id: id) }
                if try input.inspectConsumedToken(id: targetID).spelling == "\\current@color" {
                    currentColor = .nonString
                    if global { for index in colorScopes.indices { colorScopes[index] = .nonString } }
                }
            case .tokenAliasAssignment(let commandID, let prefixID, let targetID, let sourceID, let capturedID, let middleID, let syntaxIDs, _, let scope, let global):
                let command = try input.inspectConsumedToken(id: commandID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, scope == scopes.last,
                      ["\\let", "\\futurelet"].contains(command.spelling),
                      (command.spelling == "\\futurelet") == (middleID != nil), global == (prefixID != nil) else { throw ContractError.invalid("Invalid token alias assignment lifecycle") }
                if let prefixID { guard try input.inspectConsumedToken(id: prefixID).spelling == "\\global" else { throw ContractError.invalid("Invalid token alias prefix") } }
                for id in [targetID, sourceID, capturedID] + syntaxIDs + (middleID.map { [$0] } ?? []) { _ = try input.inspectConsumedToken(id: id) }
                if try input.inspectConsumedToken(id: targetID).spelling == "\\current@color" {
                    currentColor = .nonString
                    if global { for index in colorScopes.indices { colorScopes[index] = .nonString } }
                }
            case .tokenAliasExpansion(let invocationID, let outputID, let sourceID, let contributors, let builtin, let scope):
                guard scope == scopes.last, let token = capturedTokens.removeValue(forKey: outputID), token.eventIndex == eventIndex,
                      case .capturedToken(let invocation, let source, let ids) = token.origin,
                      invocation == invocationID, source == sourceID, ids == contributors,
                      token.spelling == (try input.inspectConsumedToken(id: sourceID)).spelling, outputID > invocationID else {
                    throw ContractError.invalid("Invalid captured token expansion")
                }
                if builtin { guard ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo", "\\expandafter"].contains(token.spelling) else { throw ContractError.invalid("Invalid captured builtin") } }
                for id in [invocationID, sourceID] + contributors { _ = try input.inspectConsumedToken(id: id) }
            case .standaloneSuppression(let node, let body, let controlIDs, let scope):
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      request.mode == .display, scope == nil, scopes.isEmpty,
                      !controlIDs.isEmpty, Set(controlIDs).count == controlIDs.count,
                      Int(node.rawValue) < builder.nodes.count, Int(body.rawValue) < builder.nodes.count,
                      case .row(let children) = builder.nodes[Int(node.rawValue)].kind, children == [body],
                      builder.nodes[Int(node.rawValue)].origin.recipeID == "macro-standalone-suppression",
                      standaloneSuppressions.insert(node).inserted else { throw ContractError.invalid("Invalid standalone suppression") }
                let tokens = try controlIDs.map { try input.inspectConsumedToken(id: $0) }
                guard tokens.allSatisfy({ ["\\notag", "\\nonumber"].contains($0.spelling) }),
                      builder.nodes[Int(node.rawValue)].origin.spans == builder.nodes[Int(body.rawValue)].origin.spans + tokens.flatMap({ macroPilotSpans($0.location) }) else {
                    throw ContractError.invalid("Standalone suppression lost its actual source")
                }
            case .currentColor(let commandID, let argumentIDs, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                let actual = try argumentIDs.map { try input.inspectConsumedToken(id: $0) }
                var spellings = actual.map(\.spelling)
                if spellings.first == "{" && spellings.last == "}" { spellings.removeFirst(); spellings.removeLast() }
                let specification = spellings.joined()
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, command.spelling == "\\color", !actual.isEmpty,
                      let color = DisplayColor.parse(specification) else {
                    throw ContractError.invalid("Current-color assignment differs from its actual source")
                }
                currentColor = .color(.init(command: "\\color", specification: specification, color: color,
                                            commandTokenID: commandID, argumentTokenIDs: argumentIDs))
            case .expansion(let index, let invocationID, let scope):
                guard index == expansionCount, index < trace.events.count, scope == scopes.last,
                      trace.events[index].invocationID == invocationID,
                      Int(trace.events[index].definitionID) < definitionCount else {
                    throw ContractError.invalid("Invalid ordered macro expansion")
                }
                _ = try input.inspectConsumedToken(id: invocationID)
                expansionCount += 1
            case .noExpand(let primitiveID, let targetID, let scope):
                guard macroExpandedDefinitionsEnabled, scope == scopes.last,
                      try input.inspectConsumedToken(id: primitiveID).spelling == "\\noexpand" else {
                    throw ContractError.invalid("Invalid noexpand event")
                }
                _ = try input.inspectConsumedToken(id: targetID)
            case .builtinChoice(let invocationID, let first, let second, let selected, let scope):
                let invocation = try input.inspectConsumedToken(id: invocationID)
                let expected = invocation.spelling == "\\@firstoftwo" ? 1 : 2
                guard macroBuiltinControlsEnabled, scope == scopes.last,
                      ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo"].contains(invocation.spelling), selected == expected else {
                    throw ContractError.invalid("Invalid selected builtin event")
                }
                for argument in [first, second] {
                    for ids in [argument.skippedSpaceIDs, argument.argumentIDs, argument.removedOuterBraceIDs, argument.delimiterIDs] {
                        try input.chargeRetainedSpans(ids.count)
                        for id in ids { _ = try input.inspectConsumedToken(id: id) }
                    }
                }
            case .builtinChoiceText(let invocationID, let first, let second, let selected, let scope):
                let invocation = try input.inspectConsumedToken(id: invocationID)
                let expected = invocation.spelling == "\\@secondoftwo" ? 2 : 1
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      macroBuiltinControlsEnabled, scope == scopes.last,
                      ["\\TextOrMath", "\\@firstoftwo", "\\@secondoftwo"].contains(invocation.spelling), selected == expected else {
                    throw ContractError.invalid("Invalid text-mode builtin selection")
                }
                for argument in [first, second] {
                    for ids in [argument.skippedSpaceIDs, argument.argumentIDs, argument.removedOuterBraceIDs, argument.delimiterIDs] {
                        try input.chargeRetainedSpans(ids.count)
                        for id in ids { _ = try input.inspectConsumedToken(id: id) }
                    }
                }
            case .expandAfter(let invocationID, let deferredID, let targetID, let scope):
                guard macroBuiltinControlsEnabled, scope == scopes.last,
                      try input.inspectConsumedToken(id: invocationID).spelling == "\\expandafter" else {
                    throw ContractError.invalid("Invalid expandafter event")
                }
                _ = try input.inspectConsumedToken(id: deferredID)
                _ = try input.inspectConsumedToken(id: targetID)
            case .symbol(let node, let tokenID, let scope):
                guard scope == scopes.last, symbolCount < macroSymbolBindings.count,
                      macroSymbolBindings[symbolCount].node == node,
                      macroSymbolBindings[symbolCount].tokenID == tokenID else {
                    throw ContractError.invalid("Macro symbol event differs from its actual binding or scope")
                }
                symbolCount += 1
            case .directOperator(let node, let tokenID, let scope):
                guard macroOperatorPilotEnabled, scope == scopes.last, operatorNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let intent = builder.nodes[Int(node.rawValue)].operatorIntent,
                      let definition = registry.operatorDefinition(for: try input.inspectConsumedToken(id: tokenID).spelling),
                      definition.id == intent.definitionID, definition.expansion == nil,
                      definition.kind == .symbol || definition.kind == .builtInName,
                      case .largeOperator(let symbolID, let text, _) = builder.nodes[Int(node.rawValue)].kind,
                      symbolID == definition.id, text == definition.logicalText else {
                    throw ContractError.invalid("Macro operator differs from its actual command or scope")
                }
            case .stretchArrow(let node, let commandID, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, arrowNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      let kind = StretchArrowCommand(rawValue: command.spelling),
                      let intent = builder.nodes[Int(node.rawValue)].stretchArrowIntent, intent.command == kind,
                      builder.nodes[Int(node.rawValue)].atomClassOverride == .relation,
                      case .row(let children) = builder.nodes[Int(node.rawValue)].kind,
                      children.count == (intent.hasLower ? 2 : 1),
                      children.allSatisfy({ Int($0.rawValue) < builder.nodes.count }) else {
                    throw ContractError.invalid("Stretch arrow differs from its actual command or labels")
                }
                let spans = macroPilotSpans(command.location)
                    + (intent.hasLower ? builder.nodes[Int(children[1].rawValue)].origin.spans : [])
                    + builder.nodes[Int(children[0].rawValue)].origin.spans
                guard builder.nodes[Int(node.rawValue)].origin.spans == spans else {
                    throw ContractError.invalid("Stretch arrow lost its source argument identities")
                }
            case .stackedAttachment(let wrapper, let commandID, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, Int(wrapper.rawValue) < builder.nodes.count,
                      let kind = StackedAttachmentCommand(rawValue: command.spelling),
                      case .row(let children) = builder.nodes[Int(wrapper.rawValue)].kind, children.count == 1,
                      Int(children[0].rawValue) < builder.nodes.count,
                      stackedNodes.insert(children[0]).inserted, scriptNodes.insert(children[0]).inserted else {
                    throw ContractError.invalid("Stacked attachment differs from its consumed command")
                }
                let script = builder.nodes[Int(children[0].rawValue)]
                guard case .scripts(let base, let lower, let upper, .limits) = script.kind,
                      let label = kind == .underset ? lower : upper,
                      (kind == .underset ? upper == nil : lower == nil),
                      Int(base.rawValue) < builder.nodes.count, Int(label.rawValue) < builder.nodes.count,
                      let intent = script.stackedAttachmentIntent, intent.command == kind,
                      builder.nodes[Int(wrapper.rawValue)].atomClassOverride == intent.atomClass,
                      script.origin.spans == macroPilotSpans(command.location) + builder.nodes[Int(label.rawValue)].origin.spans + builder.nodes[Int(base.rawValue)].origin.spans,
                      builder.nodes[Int(wrapper.rawValue)].origin.spans == script.origin.spans else {
                    throw ContractError.invalid("Stacked attachment lost its real arguments")
                }
                let baseNode = builder.nodes[Int(base.rawValue)]
                let classNode: NodeID
                if case .group(let child) = baseNode.kind { classNode = child } else { classNode = base }
                guard intent.atomClass == (kind == .stackrel ? .relation : binrelClass(classNode)) else {
                    throw ContractError.invalid("Stacked attachment class differs from its base")
                }
            case .compoundOperator(let node, let tokenID, let scope):
                let token = try input.inspectConsumedToken(id: tokenID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, operatorNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let definition = registry.operatorDefinition(for: token.spelling),
                      (definition.kind == .operatorNameBody || definition.id == "\\plim"),
                      let replacement = definition.expansion,
                      replacement == (try OperatorBuiltinDefinition(macroName: token.spelling)).replacement.text,
                      (definition.id == "\\plim" || (replacement.hasPrefix("\\DOTSB\\operatorname*{") && replacement.hasSuffix("}"))),
                      builder.nodes[Int(node.rawValue)].operatorIntent?.definitionID == definition.id,
                      (definition.id == "\\plim" || builder.nodes[Int(node.rawValue)].fontScope == .roman),
                      builder.nodes[Int(node.rawValue)].origin.recipeID == "finite-operator:" + definition.id,
                      builder.nodes[Int(node.rawValue)].origin.expansions.count == 1,
                      let expansion = builder.nodes[Int(node.rawValue)].origin.expansions.first,
                      expansion.operatorDefinition == (try OperatorBuiltinDefinition(macroName: token.spelling)),
                      macroPilotSpans(token.location).contains(expansion.invocation),
                      case .row(let children) = builder.nodes[Int(node.rawValue)].kind else {
                    throw ContractError.invalid("Compound operator differs from its consumed builtin")
                }
                let prefix = "\\DOTSB\\operatorname*{"
                var nameOwner = node
                var nameChildren = children
                let name: String
                if definition.id == "\\plim" {
                    guard children.count == 1, Int(children[0].rawValue) < builder.nodes.count,
                          operatorNodes.insert(children[0]).inserted else {
                        throw ContractError.invalid("Compound operator lost its inner name")
                    }
                    let inner = builder.nodes[Int(children[0].rawValue)]
                    guard inner.operatorIntent?.definitionID == "\\operatorname", inner.operatorIntent?.controls.isEmpty == true,
                          inner.fontScope == .roman, inner.origin.spans == macroPilotSpans(token.location),
                          inner.origin.expansions == [expansion], inner.origin.recipeID == "finite-operator:" + definition.id,
                          case .row(let nested) = inner.kind,
                          let first = builder.nodes[Int(node.rawValue)].operatorIntent?.controls.first,
                          first.kind == .limits, first.definitionID == definition.id, first.span == expansion.invocation else {
                        throw ContractError.invalid("Compound operator lost its implicit name or limit")
                    }
                    nameOwner = children[0]; nameChildren = nested; name = definition.logicalText
                    limitCounts[node] = 1
                } else {
                    name = String(replacement.dropFirst(prefix.count).dropLast())
                }
                let words = name.components(separatedBy: "\\,")
                var expected: [String] = []
                for (index, word) in words.enumerated() {
                    if index > 0 { expected.append("\\,") }
                    expected.append(contentsOf: word.unicodeScalars.map(String.init))
                }
                guard nameChildren.count == expected.count else { throw ContractError.invalid("Compound operator name length differs") }
                let spans = macroPilotSpans(token.location)
                for (childID, spelling) in zip(nameChildren, expected) {
                    guard Int(childID.rawValue) < builder.nodes.count else { throw ContractError.invalid("Missing compound name child") }
                    let child = builder.nodes[Int(childID.rawValue)]
                    guard child.origin.spans == spans, child.origin.expansions == [expansion],
                          child.origin.recipeID == "finite-operator:" + definition.id else {
                        throw ContractError.invalid("Compound name lost builtin provenance")
                    }
                    if spelling == "\\," {
                        guard case .row(let members) = child.kind, members.isEmpty, child.glueIntent == .thin else {
                            throw ContractError.invalid("Compound operator lost its pinned space")
                        }
                    } else {
                        guard case .atom(let text, let role, let atomClass, let variant) = child.kind,
                              text == spelling, role == .text, atomClass == .ordinary, variant == .normal,
                              let glyph = registry.operatorNameGlyph(sourceText: spelling, normalizedText: spelling, face: .mainRegular),
                              child.operatorNameAtom == .init(sourceText: spelling, normalizedText: spelling, owner: nameOwner, glyphRecipeID: glyph.id) else {
                            throw ContractError.invalid("Compound operator name differs from the pinned replacement")
                        }
                    }
                }
                namedOperatorOrigins[node] = spans
            case .namedOperator(let node, let commandID, let starID, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                let star = try starID.map { try input.inspectConsumedToken(id: $0) }
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      scope == scopes.last, operatorNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      ["\\operatorname", "\\operatornamewithlimits"].contains(command.spelling),
                      star == nil || (command.spelling == "\\operatorname" && star?.spelling == "*"),
                      let intent = builder.nodes[Int(node.rawValue)].operatorIntent,
                      intent.definitionID == (command.spelling == "\\operatornamewithlimits" ? command.spelling : (star == nil ? "\\operatorname" : "\\operatorname*")),
                      case .row(let children) = builder.nodes[Int(node.rawValue)].kind, children.count == 1,
                      Int(children[0].rawValue) < builder.nodes.count,
                      builder.nodes[Int(node.rawValue)].fontScope == .roman,
                      builder.nodes[Int(node.rawValue)].origin.recipeID == "operator:" + intent.definitionID else {
                    throw ContractError.invalid("Named operator differs from its actual command, star or body")
                }
                let expansions = builder.nodes[Int(node.rawValue)].origin.expansions
                if command.spelling == "\\operatorname" {
                    guard expansions.count == 1, let expansion = expansions.first,
                          expansion.operatorDefinition == (try OperatorBuiltinDefinition(macroName: command.spelling)),
                          macroPilotSpans(command.location).contains(expansion.invocation) else {
                        throw ContractError.invalid("Named operator lost its builtin expansion")
                    }
                } else if !expansions.isEmpty {
                    throw ContractError.invalid("Direct named operator has an invented builtin expansion")
                }
                let expected = macroPilotSpans(command.location) + (star.map { macroPilotSpans($0.location) } ?? [])
                    + builder.nodes[Int(children[0].rawValue)].origin.spans
                guard builder.nodes[Int(node.rawValue)].origin.spans.starts(with: expected) else {
                    throw ContractError.invalid("Named operator lost its command or argument provenance")
                }
                namedOperatorOrigins[node] = expected
            case .directSpace(let node, let tokenID, let scope):
                let token = try input.inspectConsumedToken(id: tokenID)
                guard (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)),
                      scope == scopes.last, spaceNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let intent = registry.explicitSpace(for: token.spelling), !intent.isNegative,
                      builder.nodes[Int(node.rawValue)].spaceIntent == intent,
                      builder.nodes[Int(node.rawValue)].origin.spans == macroPilotSpans(token.location),
                      builder.nodes[Int(node.rawValue)].origin.recipeID == AuthoringContract.spaceRecipeID,
                      case .row(let children) = builder.nodes[Int(node.rawValue)].kind, children.isEmpty else {
                    throw ContractError.invalid("Macro spacing differs from its actual token, scope or source")
                }
            case .directRelation(let node, let tokenID, let scope):
                let token = try input.inspectConsumedToken(id: tokenID)
                guard (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer),
                      scope == scopes.last, relationNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let intent = builder.nodes[Int(node.rawValue)].negatedRelationIntent,
                      intent.builtinName == token.spelling,
                      builder.nodes[Int(node.rawValue)].origin.spans == macroPilotSpans(token.location),
                      builder.nodes[Int(node.rawValue)].origin.expansions.first?.relationDefinition == (try RelationBuiltinDefinition(macroName: token.spelling)) else {
                    throw ContractError.invalid("Macro relation differs from its actual token, contributors or scope")
                }
                let generated = builder.nodes[Int(node.rawValue)].origin.expansions.first?.generatedRelation
                switch token.location {
                case .authored:
                    guard generated == nil else { throw ContractError.invalid("Authored relation has generated provenance") }
                case .generated(let id, let eventIndex, _, let contributors):
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          generated?.tokenID == id, id == tokenID, generated?.eventIndex == eventIndex,
                          generated?.contributors == contributors else {
                        throw ContractError.invalid("Generated relation is not tied to its live expansion")
                    }
                }
            case .limitControl(let node, let tokenID, let scope):
                let token = try input.inspectConsumedToken(id: tokenID)
                let index = limitCounts[node, default: 0]
                guard macroLimitControlsEnabled, scope == scopes.last, operatorNodes.contains(node),
                      Int(node.rawValue) < builder.nodes.count, let controls = builder.nodes[Int(node.rawValue)].operatorIntent?.controls,
                      index < controls.count, token.spelling == "\\" + controls[index].kind.rawValue,
                      macroPilotSpans(token.location).contains(controls[index].span) else {
                    throw ContractError.invalid("Limit control differs from the actual consumed token")
                }
                limitCounts[node] = index + 1
                if namedOperatorOrigins[node] != nil { namedOperatorOrigins[node]! += macroPilotSpans(token.location) }
            case .delimiter(let node, let commandID, let delimiterID, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                let delimiter = try input.inspectConsumedToken(id: delimiterID)
                guard macroFencePilotEnabled, scope == scopes.last, delimiterNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let intent = builder.nodes[Int(node.rawValue)].delimiterIntent,
                      let definition = registry.delimiterDefinition(for: delimiter.spelling),
                      definition.id == intent.definitionID,
                      builder.nodes[Int(node.rawValue)].origin.spans == macroPilotSpans(command.location) + macroPilotSpans(delimiter.location),
                      command.spelling == (intent.side == .left ? "\\left" : intent.side == .right ? "\\right" : intent.side == .middle ? "\\middle" : {
                          if case .fixed(let spelling, _) = intent.size { return spelling }; return ""
                      }()) else {
                    throw ContractError.invalid("Macro delimiter differs from its actual tokens or scope")
                }
                let presentation = builder.nodes[Int(node.rawValue)].presentationIntent
                if intent.side == .right {
                    switch currentColor {
                    case .color(let expected):
                        guard presentation == expected, colorNodes.insert(node).inserted else {
                            throw ContractError.invalid("Right delimiter differs from the active current-color binding")
                        }
                    case nil:
                        guard presentation == nil else { throw ContractError.invalid("Right delimiter invented a current color") }
                    case .nonString:
                        throw ContractError.invalid("Right delimiter used a non-string current-color binding")
                    }
                } else if presentation != nil {
                    throw ContractError.invalid("Only a right delimiter may carry a current-color binding")
                }
            case .groupedDelimiter(let node, let commandID, let openingID, let delimiterID, let closingID, let scope):
                let command = try input.inspectConsumedToken(id: commandID)
                let opening = try input.inspectConsumedToken(id: openingID)
                let delimiter = try input.inspectConsumedToken(id: delimiterID)
                let closing = try input.inspectConsumedToken(id: closingID)
                guard (compilerRevision == MacroCompilationContract.sharedV4CompilerProducer || compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
                      macroFencePilotEnabled, scope == scopes.last, let currentScope = scope,
                      scopeOpeners[currentScope] == openingID, groupedScopeClosers[currentScope] == nil,
                      delimiterNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      opening.spelling == "{", closing.spelling == "}",
                      let fixed = OperatorDelimiterContract.fixedCommand(command.spelling),
                      let definition = registry.delimiterDefinition(for: delimiter.spelling),
                      let intent = builder.nodes[Int(node.rawValue)].delimiterIntent,
                      intent.definitionID == definition.id, intent.side == .fixed,
                      intent.atomClass == fixed.atomClass,
                      intent.size == .fixed(command: command.spelling, size: fixed.size),
                      builder.nodes[Int(node.rawValue)].origin.spans == [command.location, opening.location, delimiter.location, closing.location].flatMap(macroPilotSpans) else {
                    throw ContractError.invalid("Grouped delimiter differs from its actual consumed tokens or scope")
                }
                try input.chargeRetainedSpans(1)
                groupedScopeClosers[currentScope] = closingID
            case .fence(let node, let left, let right, let scope):
                guard macroFencePilotEnabled, scope == scopes.last, fenceNodes.insert(node).inserted,
                      delimiterNodes.contains(left), delimiterNodes.contains(right), Int(node.rawValue) < builder.nodes.count,
                      let intent = builder.nodes[Int(node.rawValue)].fenceIntent,
                      intent.left == left, intent.right == right else {
                    throw ContractError.invalid("Macro fence differs from its actual delimiter ownership")
                }
            case .tableStretch(let beginID, let definitionID, let tokenIDs, let scope):
                let actual = try tokenIDs.map { try input.inspectConsumedToken(id: $0) }
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, scope == scopes.last,
                      Int(definitionID) < definitionCount, Int(definitionID) < trace.definitions.count,
                      try input.inspectConsumedToken(id: beginID).spelling == "\\begin", actual.count >= 2,
                      tokenIDs[0] == trace.definitions[Int(definitionID)].primitiveTokenID,
                      tokenIDs[1] == trace.definitions[Int(definitionID)].scanned.nameID,
                      actual[1].spelling == "\\arraystretch", tableStretchReads[beginID] == nil else {
                    throw ContractError.invalid("Arraystretch read lost its actual definition or scope")
                }
                let value = try ArrayStretchSyntax.parse(actual.dropFirst(2).map(\.spelling).joined())
                let origins = actual.flatMap { macroPilotSpans($0.location) }
                tableStretchReads[beginID] = .init(value: value, origin: .init(spans: origins, recipeID: "macro-table-stretch"))
            case .tableNamespace(let beginID, let scope):
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, scope == scopes.last,
                      scope != nil, try ["\\begin", "\\substack"].contains(input.inspectConsumedToken(id: beginID).spelling),
                      tableNamespaces.insert(beginID).inserted else { throw ContractError.invalid("Invalid table namespace") }
            case .substack(let node, let commandID, let argumentIDs, let separatorIDs, let scope):
                let ownerToken = try input.inspectConsumedToken(id: commandID)
                let ends = try argumentIDs.map { try input.inspectConsumedToken(id: $0) }
                let separators = try separatorIDs.map { try input.inspectConsumedToken(id: $0).spelling }
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, scope == scopes.last,
                      matrixNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      tableNamespaces.remove(commandID) != nil, ownerToken.spelling == "\\substack",
                      (ends.count == 1 || (ends.count == 2 && ends[0].spelling == "{" && ends[1].spelling == "}")),
                      separators.allSatisfy({ $0 == "\\\\" || $0 == "\\cr" }),
                      case .table(let rows, let intent) = builder.nodes[Int(node.rawValue)].kind,
                      intent.environment == .subarray, intent.columnAlignments.allSatisfy({ $0 == .center }),
                      builder.nodes[Int(node.rawValue)].origin.recipeID == AuthoringContract.substackRecipeID,
                      macroPilotSpans(ownerToken.location).allSatisfy({ builder.nodes[Int(node.rawValue)].origin.spans.contains($0) }),
                      ends.flatMap({ macroPilotSpans($0.location) }).allSatisfy({ builder.nodes[Int(node.rawValue)].origin.spans.contains($0) }),
                      separators.count == max(0, rows.count - 1) || separators.count == rows.count else {
                    throw ContractError.invalid("Substack differs from its actual argument and separator tokens")
                }
                guard scopes.count >= 2 else { throw ContractError.invalid("Substack lost its argument scope") }
                let argumentScope = scopes[scopes.count - 2]
                if argumentIDs.count == 2 {
                    guard scopeOpeners[argumentScope] == argumentIDs[0], groupedScopeClosers[argumentScope] == nil else {
                        throw ContractError.invalid("Substack argument scope does not own its opening brace")
                    }
                    groupedScopeClosers[argumentScope] = argumentIDs[1]
                } else if scopeOpeners[argumentScope] != nil {
                    throw ContractError.invalid("Unbraced substack has an unexpected argument scope")
                }
            case .matrix(let node, let beginID, let endID, let beginNameIDs, let endNameIDs, let separatorIDs, let scope):
                let beginName = try beginNameIDs.map { try input.inspectConsumedToken(id: $0).spelling }.joined()
                let endName = try endNameIDs.map { try input.inspectConsumedToken(id: $0).spelling }.joined()
                let separators = try separatorIDs.map { try input.inspectConsumedToken(id: $0).spelling }
                guard macroMatrixPilotEnabled, scope == scopes.last, matrixNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      try input.inspectConsumedToken(id: beginID).spelling == "\\begin",
                      try input.inspectConsumedToken(id: endID).spelling == "\\end",
                      let environment = registry.tableEnvironment(named: beginName) ?? (compilerRevision == MacroCompilationContract.sharedV15CompilerProducer ? ["align": TableEnvironment.alignStar, "gather": .gatherStar, "alignat": .alignatStar, "equation": .equationStar][beginName] : nil), endName == beginName,
                      beginName == "matrix" || (macroExpandedStructuralEnabled && (TeXMacroMatrixFrame.historical.contains(environment)
                        || (compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && TeXMacroMatrixFrame.currentOnly.contains(environment)))),
                      separators.allSatisfy({ $0 == "&" || $0 == "\\\\" || (compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && $0 == "\\cr") }),
                      (compilerRevision != MacroCompilationContract.sharedV15CompilerProducer || tableNamespaces.remove(beginID) != nil),
                      case .table(let rows, let intent) = builder.nodes[Int(node.rawValue)].kind,
                      intent.stretch == tableStretchReads.removeValue(forKey: beginID),
                      intent.environment == environment,
                      (intent.authoredEnvironmentName == nil ? environment.rawValue == beginName : intent.authoredEnvironmentName == beginName),
                      (separators.count == max(0, rows.flatMap({ $0 }).filter({ builder.nodes[Int($0.rawValue)].origin.recipeID != TableContract.paddingRecipeID }).count - 1)
                       || (compilerRevision == MacroCompilationContract.sharedV15CompilerProducer && ["\\\\", "\\cr"].contains(separators.last ?? "")
                           && separators.count == rows.flatMap({ $0 }).filter({ builder.nodes[Int($0.rawValue)].origin.recipeID != TableContract.paddingRecipeID }).count)) else {
                    throw ContractError.invalid("Macro matrix differs from its consumed structure or scope")
                }
                if environment.isDisplayEnvironment {
                    let begin = try input.inspectConsumedToken(id: beginID)
                    let end = try input.inspectConsumedToken(id: endID)
                    guard let bname = beginNameIDs.first, let ename = endNameIDs.first,
                          let actual = intent.displayProvenance, actual.macroBound == true,
                          actual.beginCommand == macroPilotSpans(begin.location).last,
                          actual.endCommand == macroPilotSpans(end.location).last,
                          actual.beginName == macroPilotSpans(try input.inspectConsumedToken(id: bname).location).last,
                          actual.endName == macroPilotSpans(try input.inspectConsumedToken(id: ename).location).last,
                          (beginNameIDs + endNameIDs).allSatisfy({ id in
                              guard let token = try? input.inspectConsumedToken(id: id) else { return false }
                              return macroPilotSpans(token.location).allSatisfy { builder.nodes[Int(node.rawValue)].origin.spans.contains($0) }
                          }) else { throw ContractError.invalid("Display provenance differs from consumed tokens") }
                }
                if environment.isAlignment {
                    for row in rows {
                        for (column, cell) in row.enumerated() where !column.isMultiple(of: 2) {
                            let wrapper = builder.nodes[Int(cell.rawValue)]
                            if wrapper.origin.recipeID == TableContract.paddingRecipeID { continue }
                            guard wrapper.origin.recipeID == "table-aligned-cell", case .row(let parts) = wrapper.kind, parts.count == 2,
                                  Int(parts[0].rawValue) < builder.nodes.count, Int(parts[1].rawValue) < builder.nodes.count,
                                  case .group(let empty) = builder.nodes[Int(parts[0].rawValue)].kind,
                                  Int(empty.rawValue) < builder.nodes.count, case .row(let none) = builder.nodes[Int(empty.rawValue)].kind, none.isEmpty,
                                  builder.nodes[Int(parts[0].rawValue)].origin.recipeID == TableContract.alignmentPrefixRecipeID,
                                  builder.nodes[Int(empty.rawValue)].origin.recipeID == TableContract.alignmentPrefixRecipeID,
                                  let first = builder.nodes[Int(parts[1].rawValue)].origin.spans.first,
                                  builder.nodes[Int(empty.rawValue)].origin.spans == [SourceSpan(source: first.source, start: first.start, end: first.start)],
                                  builder.nodes[Int(parts[0].rawValue)].origin.spans == builder.nodes[Int(empty.rawValue)].origin.spans,
                                  wrapper.origin.spans == builder.nodes[Int(parts[1].rawValue)].origin.spans,
                                  alignmentPrefixNodes.insert(parts[0]).inserted, alignmentPrefixNodes.insert(empty).inserted else {
                                throw ContractError.invalid("Aligned-cell prefix differs from its actual cell")
                            }
                        }
                    }
                }
            case .matrixFence(let node, let table, let scope):
                guard macroExpandedStructuralEnabled, scope == scopes.last, matrixNodes.contains(table),
                      matrixFenceNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      let fence = builder.nodes[Int(node.rawValue)].fenceIntent, fence.body == table,
                      case .table(_, let intent) = builder.nodes[Int(table.rawValue)].kind,
                      let endpoints = TeXMacroMatrixFrame.delimiters(for: intent.environment),
                      let left = registry.delimiterDefinition(for: endpoints.0),
                      let right = registry.delimiterDefinition(for: endpoints.1),
                      Int(fence.left.rawValue) < builder.nodes.count, Int(fence.right.rawValue) < builder.nodes.count,
                      builder.nodes[Int(fence.left.rawValue)].delimiterIntent?.definitionID == left.id,
                      builder.nodes[Int(fence.right.rawValue)].delimiterIntent?.definitionID == right.id,
                      builder.nodes[Int(fence.left.rawValue)].origin.recipeID == TableContract.fenceRecipeID,
                      builder.nodes[Int(fence.right.rawValue)].origin.recipeID == TableContract.fenceRecipeID,
                      matrixDelimiterNodes.insert(fence.left).inserted, matrixDelimiterNodes.insert(fence.right).inserted else {
                    throw ContractError.invalid("Matrix fence differs from its selected environment")
                }
            case .arrayPreamble(let node, let tokenIDs, let scope):
                let actual = try tokenIDs.map { try input.inspectConsumedToken(id: $0) }
                var alignments: [TableColumnAlignment] = [], rules: [TableRule] = []
                for token in actual {
                    switch token.spelling {
                    case "l": alignments.append(.left)
                    case "c": alignments.append(.center)
                    case "r": alignments.append(.right)
                    case " ": break
                    case "|", ":": rules.append(.init(boundary: alignments.count, style: token.spelling == "|" ? .solid : .dashed,
                        origin: .init(spans: macroPilotSpans(token.location), recipeID: "W14.authoring.vertical-rule.v1")))
                    default: throw ContractError.invalid("Array preamble contains an unselected token")
                    }
                }
                guard macroExpandedStructuralEnabled, scope == scopes.last, matrixNodes.contains(node),
                      arrayPreambleNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      case .table(_, let intent) = builder.nodes[Int(node.rawValue)].kind, intent.environment.isArray,
                      intent.columnAlignments == Array(alignments.prefix(intent.columnAlignments.count)),
                      alignments.count >= intent.columnAlignments.count, (intent.authoring?.verticalRules ?? []) == rules else {
                    throw ContractError.invalid("Array alignment or rules differ from its actual preamble")
                }
            case .tableDistance(let node, let row, let tokenIDs, let scope):
                let actual = try tokenIDs.map { try input.inspectConsumedToken(id: $0) }
                guard macroExpandedStructuralEnabled, scope == scopes.last, matrixNodes.contains(node),
                      Int(node.rawValue) < builder.nodes.count, actual.count >= 3,
                      actual[0].spelling == "\\\\", actual[1].spelling == "[", actual.last?.spelling == "]",
                      case .table(_, let intent) = builder.nodes[Int(node.rawValue)].kind,
                      let distances = intent.authoring?.rowDistances else { throw ContractError.invalid("Table distance has no actual table or tokens") }
                let index = tableDistanceCounts[node, default: 0], text = actual.dropFirst(2).dropLast().map(\.spelling).joined()
                let parsed = try FeatureSizeSyntax.parse(text, range: 0..<0)
                guard index < distances.count, let unit = TableLengthUnit(rawValue: parsed.value.unit.rawValue),
                      distances[index].row == row, distances[index].length == TableLength(value: parsed.value.value, unit: unit),
                      distances[index].origin == NotationOrigin(spans: actual.flatMap { macroPilotSpans($0.location) }, recipeID: "W14.authoring.row-distance.v1") else {
                    throw ContractError.invalid("Table distance differs from its actual tokens")
                }
                tableDistanceCounts[node] = index + 1
            case .tableRules(let node, let tokenIDs, let boundaries, let scope):
                let actual = try tokenIDs.map { try input.inspectConsumedToken(id: $0) }
                guard macroExpandedStructuralEnabled, scope == scopes.last, matrixNodes.contains(node),
                      tableRuleNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      tokenIDs.count == boundaries.count, case .table(_, let intent) = builder.nodes[Int(node.rawValue)].kind else {
                    throw ContractError.invalid("Table rules have no actual table")
                }
                let rules = zip(actual, boundaries).map { token, boundary in
                    TableRule(boundary: boundary, style: token.spelling == "\\hline" ? .solid : .dashed,
                        origin: .init(spans: macroPilotSpans(token.location), recipeID: "W14.authoring.horizontal-rule.v1"))
                }
                guard actual.allSatisfy({ ["\\hline", "\\hdashline"].contains($0.spelling) }),
                      intent.authoring?.horizontalRules == rules else { throw ContractError.invalid("Horizontal rules differ from actual tokens") }
            case .tableOptions(let node, let tokenIDs, let scope):
                let spellings = try tokenIDs.map { try input.inspectConsumedToken(id: $0).spelling }
                guard macroExpandedStructuralEnabled, scope == scopes.last, matrixNodes.contains(node),
                      tableOptionNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count,
                      case .table(_, let intent) = builder.nodes[Int(node.rawValue)].kind else {
                    throw ContractError.invalid("Table options have no actual table")
                }
                if intent.environment.isStarred {
                    let compact = spellings.filter { $0 != " " }
                    let selected: TableColumnAlignment
                    if compact.isEmpty { selected = .center }
                    else {
                        guard compact.count == 3, compact[0] == "[", compact[2] == "]", ["l", "c", "r"].contains(compact[1]) else {
                            throw ContractError.invalid("Starred matrix alignment differs from its source")
                        }
                        selected = compact[1] == "l" ? .left : compact[1] == "r" ? .right : .center
                    }
                    guard intent.columnAlignments.allSatisfy({ $0 == selected }) else { throw ContractError.invalid("Starred matrix lost its selected alignment") }
                } else if intent.environment == .subarray {
                    var content = spellings
                    if content.first == "{" && content.last == "}" { content.removeFirst(); content.removeLast() }
                    let selected = content.filter { $0 != " " }.joined()
                    guard ["l", "c"].contains(selected),
                          intent.columnAlignments.allSatisfy({ $0 == (selected == "l" ? .left : .center) }) else {
                        throw ContractError.invalid("Subarray alignment differs from its source")
                    }
                } else if intent.environment == .alignedat || intent.environment == .alignatStar {
                    var digits = spellings
                    if digits.first == "{" && digits.last == "}" { digits.removeFirst(); digits.removeLast() }
                    let text = digits.filter { $0 != " " }.joined()
                    let optionSpans = try tokenIDs.flatMap { try macroPilotSpans(input.inspectConsumedToken(id: $0).location) }
                    guard !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }),
                          let count = Int(text), count > 0, count <= TableContract.maximumColumns / 2,
                          intent.alignmentPairs == count, intent.columnAlignments.count == count * 2,
                          (intent.environment != .alignatStar || intent.displayProvenance?.alignmentPairArgument?.spans == optionSpans) else {
                        throw ContractError.invalid("Alignedat pair count differs from its source")
                    }
                } else { throw ContractError.invalid("Unexpected table options") }
            case .scripts(let node, let lower, let upper, let scope):
                guard macroScriptsEnabled, scope == scopes.last, scriptNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      case .scripts(_, let lowerNode, let upperNode, _) = builder.nodes[Int(node.rawValue)].kind,
                      (lowerNode != nil) == (lower != nil), (upperNode != nil) == (upper != nil) else {
                    throw ContractError.invalid("Invalid macro script node or scope")
                }
                if let lower { guard try input.inspectConsumedToken(id: lower).spelling == "_" else { throw ContractError.invalid("Invalid lower script token") } }
                if let upper { guard try input.inspectConsumedToken(id: upper).spelling == "^" else { throw ContractError.invalid("Invalid upper script token") } }
            case .structure(let node, let commandID, let scope):
                guard macroStructuresEnabled, scope == scopes.last,
                      Int(node.rawValue) < builder.nodes.count else { throw ContractError.invalid("Invalid macro structure node or scope") }
                let token = try input.inspectConsumedToken(id: commandID)
                let owner = builder.nodes[Int(node.rawValue)]
                switch (token.spelling, owner.kind) {
                case ("\\frac", .fraction), ("\\sqrt", .radical):
                    guard structureNodes.insert(node).inserted else { throw ContractError.invalid("Duplicate macro structure") }
                case (_, .fraction(let numerator, let denominator, _, _)):
                    let infix = [FeatureFractionCommand.over, .choose, .atop, .brace, .brack, .above]
                    let numeratorSpans = builder.nodes.indices.contains(Int(numerator.rawValue)) ? builder.nodes[Int(numerator.rawValue)].origin.spans : []
                    let denominatorSpans = builder.nodes.indices.contains(Int(denominator.rawValue)) ? builder.nodes[Int(denominator.rawValue)].origin.spans : []
                    let metadataIDs = macroFractionMetadata[node] ?? []
                    var metadataSpans: [SourceSpan] = []
                    for id in metadataIDs { metadataSpans += macroPilotSpans(try input.inspectConsumedToken(id: id).location) }
                    let parsedSpans = owner.generalizedFractionIntent?.macroProvenance?.parsedDelimiterOrigins?.flatMap(\.spans) ?? []
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          let intent = owner.generalizedFractionIntent,
                          intent.command.isPrimary || intent.command == .cfrac || intent.command == .genfrac || infix.contains(intent.command),
                          (intent.command == .genfrac || intent.command == .above) == !metadataIDs.isEmpty,
                          intent.command.command == token.spelling,
                          Int(numerator.rawValue) < builder.nodes.count, Int(denominator.rawValue) < builder.nodes.count,
                          owner.origin.spans == (infix.contains(intent.command)
                            ? numeratorSpans + macroPilotSpans(token.location) + metadataSpans + denominatorSpans
                            : macroPilotSpans(token.location) + metadataSpans + parsedSpans + numeratorSpans + denominatorSpans),
                          structureNodes.insert(node).inserted else {
                        throw ContractError.invalid("Macro fraction does not match its consumed command")
                    }
                    if !intent.command.isPrimary {
                        guard let provenance = intent.macroProvenance, provenance.commandTokenID == commandID,
                              provenance.commandOrigin.spans == macroPilotSpans(token.location),
                              provenance.metadataTokenIDs.flatMap({ $0 }) == metadataIDs,
                              provenance.arguments.suffix(2).map(\.origin.spans) == [numeratorSpans, denominatorSpans],
                              provenance.arguments.dropLast(2).flatMap(\.origin.spans) == metadataSpans else {
                            throw ContractError.invalid("Macro fraction provenance does not match consumed tokens")
                        }
                        for (argument, ids) in zip(provenance.arguments.dropLast(2), provenance.metadataTokenIDs) {
                            var actual: [SourceSpan] = []
                            for id in ids { actual += macroPilotSpans(try input.inspectConsumedToken(id: id).location) }
                            guard argument.origin.spans == actual else {
                                throw ContractError.invalid("Macro fraction metadata differs from its token origins")
                            }
                        }
                        if intent.command == .genfrac {
                            guard let roots = macroFractionDelimiterRoots[node], roots.count == 2,
                                  provenance.parsedDelimiterOrigins == roots.map({ builder.nodes[Int($0.rawValue)].origin }),
                                  try macroFractionDelimiter(roots[0], cls: .open, input: input) == intent.leftDelimiterID,
                                  try macroFractionDelimiter(roots[1], cls: .close, input: input) == intent.rightDelimiterID else {
                                throw ContractError.invalid("Fraction delimiter classification differs from its parsed arguments")
                            }
                        }
                        if case .explicit = intent.thickness {
                            guard intent.thicknessOrigin?.spans == provenance.arguments.first(where: { $0.role == .thickness })?.origin.spans else {
                                throw ContractError.invalid("Macro fraction thickness provenance does not match its argument")
                            }
                        }
                    }
                case (_, .row(let children)):
                    if let presentation = owner.presentationIntent {
                        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                              (["\\color", "\\textcolor", "\\colorbox", "\\fcolorbox", "\\fbox"].contains(token.spelling) || presentation.enclosure != nil), presentation.command == token.spelling,
                              presentation.commandTokenID == commandID, children.count == 1,
                              Int(children[0].rawValue) < builder.nodes.count, colorNodes.insert(node).inserted else {
                            throw ContractError.invalid("Color scope differs from its consumed command or body")
                        }
                        let border = try presentation.borderArgumentTokenIDs.map { try input.inspectConsumedToken(id: $0) }
                        var borderSpellings = border.map(\.spelling)
                        if borderSpellings.first == "{" && borderSpellings.last == "}" { borderSpellings.removeFirst(); borderSpellings.removeLast() }
                        guard (presentation.borderSpecification == nil && border.isEmpty) ||
                              (borderSpellings.joined() == presentation.borderSpecification && presentation.borderSpecification.flatMap(DisplayColor.parse) == presentation.borderColor) else {
                            throw ContractError.invalid("Color-box border differs from consumed tokens")
                        }
                        let actual = try presentation.argumentTokenIDs.map { try input.inspectConsumedToken(id: $0) }
                        var spellings = actual.map(\.spelling)
                        if spellings.first == "{" && spellings.last == "}" { spellings.removeFirst(); spellings.removeLast() }
                        let spans = actual.flatMap { macroPilotSpans($0.location) }
                        let braces = try presentation.bodyBraceTokenIDs.map { try input.inspectConsumedToken(id: $0) }
                        guard braces.isEmpty || braces.map(\.spelling) == ["{", "}"] else { throw ContractError.invalid("Color body lost its actual braces") }
                        let prefix = braces.prefix(1).flatMap { macroPilotSpans($0.location) }
                        let suffix = braces.dropFirst().flatMap { macroPilotSpans($0.location) }
                        guard (presentation.usesForegroundBorder || presentation.enclosure != nil ? (actual.isEmpty && presentation.specification == "transparent") : spellings.joined() == presentation.specification),
                              DisplayColor.parse(presentation.specification) == presentation.color,
                              owner.origin.spans == macroPilotSpans(token.location) + border.flatMap { macroPilotSpans($0.location) } + spans + prefix + builder.nodes[Int(children[0].rawValue)].origin.spans + suffix else {
                            throw ContractError.invalid("Color specification differs from consumed tokens")
                        }
                        break
                    }
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          let font = registry.fontCommand(for: token.spelling), children.count == 1,
                          owner.fontScope == font.alphabet, owner.origin.recipeID == "macro-font:" + font.spelling,
                          Int(children[0].rawValue) < builder.nodes.count,
                          owner.origin.spans == macroPilotSpans(token.location) + builder.nodes[Int(children[0].rawValue)].origin.spans,
                          fontNodes.insert(node).inserted else {
                        throw ContractError.invalid("Macro font scope differs from its consumed command or body")
                    }
                default: throw ContractError.invalid("Macro structure does not match its consumed command")
                }
            case .decoration(let node, let commandID, let scope):
                guard (macroBracePilotEnabled || macroAccentPilotEnabled), scope == scopes.last, decorationNodes.insert(node).inserted,
                      Int(node.rawValue) < builder.nodes.count,
                      let intent = builder.nodes[Int(node.rawValue)].decorationIntent,
                      ((macroBracePilotEnabled && intent.kind.recipe == .brace) ||
                       (macroAccentPilotEnabled && intent.kind.recipe == .fixedAccent) ||
                       (macroExpandedStructuralEnabled && featureSelection?.admits(intent.kind) == true && [.stretchAccent, .rule].contains(intent.kind.recipe))),
                      try input.inspectConsumedToken(id: commandID).spelling == intent.kind.command else {
                    throw ContractError.invalid("Macro decoration differs from its actual command or scope")
                }
            case .centeredDots(let node, let invocationID, let futureID, let scope):
                guard macroCenteredDotsPilotEnabled, scope == scopes.last, dotsNodes.insert(node).inserted, dotsCount < macroDotsBindings.count,
                      macroDotsBindings[dotsCount].node == node, macroDotsBindings[dotsCount].invocationID == invocationID,
                      macroDotsBindings[dotsCount].futureID == futureID,
                      try input.inspectConsumedToken(id: invocationID).spelling == "\\cdots" else {
                    throw ContractError.invalid("Macro dots event differs from its actual invocation or scope")
                }
                let future = try futureID.map { try input.inspectConsumedToken(id: $0).spelling }
                guard KaTeX0191Dots.resolve(.centered, expandedNext: nil, expandedNextFamily: nil, future: future) == [.centered] else {
                    throw ContractError.invalid("Macro dots event omitted required pinned spacing")
                }
                dotsCount += 1
            case .textMathTransition(let node, let openingID, let closingID, let scope):
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, scope == scopes.last,
                      textMathNodes.insert(node).inserted, Int(node.rawValue) < builder.nodes.count else { throw ContractError.invalid("Invalid text math event") }
                let opening = try input.inspectConsumedToken(id: openingID), closing = try input.inspectConsumedToken(id: closingID)
                let owner = builder.nodes[Int(node.rawValue)]
                guard case .macroMathTransition(let delimiter, let open, let close, let contributors) = owner.textIntent,
                      open == openingID, close == closingID, case .row(let children) = owner.kind, children.count == 1,
                      Int(children[0].rawValue) < builder.nodes.count, owner.mathStyle == .text,
                      owner.origin.recipeID == "macro-text-math-transition", opening.spelling == (delimiter == .dollar ? "$" : "\\("),
                      closing.spelling == (delimiter == .dollar ? "$" : "\\)"),
                      contributors == macroPilotSpans(opening.location) + builder.nodes[Int(children[0].rawValue)].origin.spans + macroPilotSpans(closing.location),
                      owner.origin.spans == contributors else { throw ContractError.invalid("Text math transition lost its actual delimiters") }
                textMathCount += 1
            case .textLeaf(let node, let tokenID, let scope):
                guard macroAuthoredTextPilotEnabled, scope == scopes.last, textLeafCount < macroTextLeafBindings.count,
                      macroTextLeafBindings[textLeafCount].node == node, macroTextLeafBindings[textLeafCount].tokenID == tokenID,
                      Int(node.rawValue) < builder.nodes.count else {
                    throw ContractError.invalid("Macro text leaf differs from its actual token or scope")
                }
                let token = try input.inspectConsumedToken(id: tokenID)
                let leaf = builder.nodes[Int(node.rawValue)]
                switch leaf.textIntent {
                case .leaf: guard case .authored = token.location else { throw ContractError.invalid("Generated text was labeled authored") }
                case .generatedLeaf(let kind, let recordedID, let contributors, let logical):
                    guard (compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
                          case .generated = token.location, recordedID == tokenID,
                          contributors == macroPilotSpans(token.location), leaf.origin.spans == contributors,
                          ((kind == .space && token.spelling == " " && logical == "\u{00a0}") ||
                           (kind == .ordinary && logical == token.spelling) ||
                           (compilerRevision == MacroCompilationContract.sharedV15CompilerProducer &&
                            TextControlLiteral.resolve(token.spelling).map { $0.kind == kind && $0.logical == logical } == true)) else {
                        throw ContractError.invalid("Generated text leaf differs from its consumed token and contributors")
                    }
                case .macroLigatureLeaf(let ids, let contributors, let logical):
                    let tokens = try ids.map { try input.inspectConsumedToken(id: $0) }
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          ids.last == tokenID, Set(ids).count == ids.count,
                          TextControlLiteral.ligature(tokens.map(\.spelling).joined()) == logical,
                          contributors == tokens.flatMap({ macroPilotSpans($0.location) }),
                          leaf.origin.spans == contributors else {
                        throw ContractError.invalid("Text ligature differs from its consumed tokens")
                    }
                case .macroAccentLeaf(let accent, let commandID, let baseID, let contributors, let logical):
                    let command = try input.inspectConsumedToken(id: commandID)
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          command.spelling == accent.rawValue, baseID == tokenID,
                          let scalar = UnicodeScalar(accent.logicalCombiningScalar),
                          logical.utf8.elementsEqual(((TextControlLiteral.resolve(token.spelling)?.logical ?? token.spelling) + String(scalar)).utf8),
                          SharedTextUnicodeV15.accentCommand(for: logical) == accent,
                          contributors == macroPilotSpans(command.location) + macroPilotSpans(token.location),
                          leaf.origin.spans == contributors else {
                        throw ContractError.invalid("Macro text accent differs from consumed tokens")
                    }
                default: throw ContractError.invalid("Macro text binding does not name a text leaf")
                }
                textLeafCount += 1
            case .textScope(let node, let commandID, let openingID, let closingID, let scope):
                guard macroAuthoredTextPilotEnabled, scope == scopes.last, textScopeCount < macroTextScopeBindings.count,
                      macroTextScopeBindings[textScopeCount].node == node, macroTextScopeBindings[textScopeCount].commandID == commandID,
                      macroTextScopeBindings[textScopeCount].openingID == openingID, macroTextScopeBindings[textScopeCount].closingID == closingID,
                      Int(node.rawValue) < builder.nodes.count else {
                    throw ContractError.invalid("Macro text scope differs from its actual command or delimiters")
                }
                let command = try input.inspectConsumedToken(id: commandID)
                let opening = try input.inspectConsumedToken(id: openingID)
                let closing = try input.inspectConsumedToken(id: closingID)
                guard (opening.spelling == "{" && closing.spelling == "}") ||
                      (openingID == closingID && ["\\colorbox", "\\fcolorbox", "\\fbox", "\\sout", "\\tag", "\\angl"].contains(command.spelling)) else {
                    throw ContractError.invalid("Macro text scope lacks its actual argument")
                }
                let owner = builder.nodes[Int(node.rawValue)]
                switch owner.textIntent {
                case .scope:
                    guard command.spelling == "\\text" else { throw ContractError.invalid("Unexpected authored text command") }
                case .macroScope(let style, let c, let o, let z, let contributors, _):
                    guard (compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
                          style.rawValue == command.spelling, c == commandID, o == openingID, z == closingID,
                          contributors == macroPilotSpans(command.location) + macroPilotSpans(opening.location) + macroPilotSpans(closing.location),
                          owner.origin.spans == contributors else { throw ContractError.invalid("Macro text owner lost its token provenance") }
                case .macroBoxScope(let name, let c, let o, let z, let contributors, _):
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          ["\\colorbox", "\\fcolorbox", "\\fbox", "\\sout", "\\tag", "\\angl"].contains(name), name == command.spelling,
                          c == commandID, o == openingID, z == closingID,
                          contributors == macroPilotSpans(command.location) + macroPilotSpans(opening.location) + (openingID == closingID ? [] : macroPilotSpans(closing.location)),
                          owner.origin.spans == contributors else { throw ContractError.invalid("Color-box text scope lost its source") }
                case .macroTextGroup(let o, let z, let contributors):
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          commandID == openingID, o == openingID, z == closingID,
                          contributors == macroPilotSpans(opening.location) + macroPilotSpans(closing.location),
                          owner.origin.spans == contributors else { throw ContractError.invalid("Text group lost its actual braces") }
                case .macroAccentPrimitive(let accent, let c, let baseCommandID, let o, let z, let contributors, _):
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          accent.rawValue == command.spelling, c == commandID, o == openingID, z == closingID,
                          case .row(let children) = owner.kind, children.count == 1,
                          Int(children[0].rawValue) < builder.nodes.count,
                          case .macroScope(_, let childCommand, let childOpen, let childClose, _, _) = builder.nodes[Int(children[0].rawValue)].textIntent,
                          childCommand == baseCommandID, childOpen == openingID, childClose == closingID,
                          contributors == macroPilotSpans(command.location) + builder.nodes[Int(children[0].rawValue)].origin.spans,
                          owner.origin.spans == contributors else { throw ContractError.invalid("Primitive accent lost its argument identity") }
                case .macroAccentScope(let accent, let c, let o, let z, let contributors, _):
                    guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                          accent.rawValue == command.spelling, c == commandID, o == openingID, z == closingID,
                          contributors == macroPilotSpans(command.location) + macroPilotSpans(opening.location) + macroPilotSpans(closing.location),
                          owner.origin.spans == contributors else { throw ContractError.invalid("Grouped accent lost its token provenance") }
                default: throw ContractError.invalid("Missing macro text owner")
                }
                textScopeCount += 1
            }
        }
        guard builder.nodes.filter({ $0.presentationIntent != nil }).count == colorNodes.count else {
            throw ContractError.invalid("Unbound macro color scope")
        }
        guard builder.nodes.filter({ $0.stretchArrowIntent != nil }).count == arrowNodes.count else {
            throw ContractError.invalid("Unbound macro stretch arrow")
        }
        guard builder.nodes.filter({ $0.stackedAttachmentIntent != nil }).count == stackedNodes.count else {
            throw ContractError.invalid("Unbound macro stacked attachment")
        }
        guard builder.nodes.filter({ if case .scripts = $0.kind { true } else { false } }).count == scriptNodes.count else {
            throw ContractError.invalid("Unbound macro script node")
        }
        guard builder.nodes.filter({ if case .fraction = $0.kind { true } else if case .radical = $0.kind { true } else { false } }).count == structureNodes.count else {
            throw ContractError.invalid("Unbound macro structure node")
        }
        guard builder.nodes.filter({ $0.origin.recipeID?.hasPrefix("macro-font:") == true }).count == fontNodes.count else {
            throw ContractError.invalid("Unbound macro font scope")
        }
        guard builder.nodes.filter({ $0.decorationIntent != nil }).count == decorationNodes.count else {
            throw ContractError.invalid("Unbound macro decoration node")
        }
        guard builder.nodes.filter({ $0.operatorIntent != nil }).count == operatorNodes.count else {
            throw ContractError.invalid("Unbound macro operator node")
        }
        guard builder.nodes.filter({ $0.spaceIntent != nil }).count == spaceNodes.count else {
            throw ContractError.invalid("Macro spacing has no authenticated token binding")
        }
        guard builder.nodes.filter({ $0.negatedRelationIntent != nil }).count == relationNodes.count else {
            throw ContractError.invalid("Macro relation has no authenticated token binding")
        }
        guard namedOperatorOrigins.allSatisfy({ node, spans in builder.nodes[Int(node.rawValue)].origin.spans == spans }) else {
            throw ContractError.invalid("Named operator limit-control provenance differs from its actual tokens")
        }
        guard operatorNodes.allSatisfy({ id in builder.nodes[Int(id.rawValue)].operatorIntent?.controls.count == limitCounts[id, default: 0] }) else {
            throw ContractError.invalid("Unbound macro limit control")
        }
        guard delimiterNodes.isDisjoint(with: matrixDelimiterNodes), fenceNodes.isDisjoint(with: matrixFenceNodes),
              builder.nodes.filter({ $0.delimiterIntent != nil }).count == delimiterNodes.count + matrixDelimiterNodes.count,
              builder.nodes.filter({ $0.fenceIntent != nil }).count == fenceNodes.count + matrixFenceNodes.count,
              macroFenceStack.isEmpty else { throw ContractError.invalid("Unbound macro fence or delimiter") }
        guard Set(builder.nodes.filter({ $0.origin.recipeID == "macro-standalone-suppression" }).map(\.id)) == standaloneSuppressions else {
            throw ContractError.invalid("Unbound standalone suppression")
        }
        let standaloneNodes = builder.nodes.filter { if case .table(_, let intent) = $0.kind { return intent.standaloneTag == true }; return false }
        let standaloneBindings = equationBindings.filter { $0.name == "standalone" }
        guard standaloneNodes.count == standaloneBindings.count,
              Set(standaloneNodes.map { $0.id }) == Set(standaloneBindings.map { $0.node }),
              builder.nodes.filter({ if case .table(_, let intent) = $0.kind { intent.standaloneTag != true } else { false } }).count == matrixNodes.count,
              macroMatrixStack.isEmpty, macroEquationContexts.isEmpty, tableNamespaces.isEmpty, tableStretchReads.isEmpty else { throw ContractError.invalid("Unbound macro matrix") }
        guard matrixNodes.allSatisfy({ node in
                  if case .table(_, let intent) = builder.nodes[Int(node.rawValue)].kind { return (intent.authoring?.rowDistances.count ?? 0) == tableDistanceCounts[node, default: 0] }; return false
              }) else { throw ContractError.invalid("Unbound table row distance") }
        guard builder.nodes.filter({ if case .table(_, let intent) = $0.kind { return intent.environment.isStarred || intent.environment == .alignedat || intent.environment == .alignatStar || (intent.environment == .subarray && $0.origin.recipeID != AuthoringContract.substackRecipeID) }; return false }).count == tableOptionNodes.count,
              builder.nodes.filter({ if case .table(_, let intent) = $0.kind { return !(intent.authoring?.horizontalRules ?? []).isEmpty }; return false }).count == tableRuleNodes.count,
              builder.nodes.filter({ $0.origin.recipeID == TableContract.alignmentPrefixRecipeID }).count == alignmentPrefixNodes.count else {
            throw ContractError.invalid("Unbound table options or alignment prefixes")
        }
        guard builder.nodes.filter({ if case .table(_, let intent) = $0.kind { intent.environment.isArray } else { false } }).count == arrayPreambleNodes.count else {
            throw ContractError.invalid("Unbound array preamble")
        }
        guard dotsCount == macroDotsBindings.count else { throw ContractError.invalid("Unbound macro dots node") }
        guard textLeafCount == macroTextLeafBindings.count, textScopeCount == macroTextScopeBindings.count,
              builder.nodes.filter({ $0.textIntent != nil }).count == textLeafCount + textScopeCount + textMathCount
                + generatedEquationAtoms.count + equationBindings.reduce(0, { count, binding in
                    if case .table(_, let intent) = builder.nodes[Int(binding.node.rawValue)].kind { return count + intent.rowTags.count }
                    return count
                }) else {
            throw ContractError.invalid("Unbound macro text node")
        }
        guard scopes.isEmpty, scopeOpeners.isEmpty, groupedScopeClosers.isEmpty, definitionCount == trace.definitions.count,
              expansionCount == trace.events.count, symbolCount == macroSymbolBindings.count else {
            throw ContractError.invalid("Incomplete macro lifecycle")
        }
        let macroGenerated = trace.generated.filter { if case .capturedToken = $0.origin { false } else { true } }
        var generatedIndex = 0
        for (index, expansion) in trace.events.enumerated() {
            for output in expansion.output {
                try input.chargeRetainedSpans(1)
                guard generatedIndex < macroGenerated.count else { throw ContractError.invalid("Missing generated macro token") }
                let generated = macroGenerated[generatedIndex]
                guard generated.eventIndex == index, generated.origin == output.origin,
                      generated.spelling.utf8.elementsEqual(output.spelling.utf8), generated.id > expansion.invocationID else {
                    throw ContractError.invalid("Generated token differs from its actual expansion")
                }
                generatedIndex += 1
            }
        }
        guard generatedIndex == macroGenerated.count else { throw ContractError.invalid("Unowned generated macro token") }
        guard capturedTokens.isEmpty else { throw ContractError.invalid("Unowned captured token") }
    }

    private func validateMacroPilotBindings(input: TextMacroParserCursor) throws {
        guard macroSymbolBindings.count <= request.budgets.nodes else { throw ContractError.limitExceeded("macro symbol bindings") }
        let (work, overflow) = macroSymbolBindings.count.multipliedReportingOverflow(by: 2)
        guard !overflow else { throw ContractError.limitExceeded("macro binding work") }
        try input.chargeRetainedSpans(work)
        var boundNodes = Set<NodeID>(), boundTokens = Set<UInt32>()
        for binding in macroSymbolBindings {
            guard boundNodes.insert(binding.node).inserted, boundTokens.insert(binding.tokenID).inserted,
                  Int(binding.node.rawValue) < builder.nodes.count else { throw ContractError.invalid("Duplicate macro symbol binding") }
            let token = try input.inspectConsumedToken(id: binding.tokenID)
            let node = builder.nodes[Int(binding.node.rawValue)]
            guard token.spelling.utf8.elementsEqual(binding.spelling.utf8), case .atom = node.kind, let symbol = symbols[Array(token.spelling.utf8)], symbol.limits == nil,
                  symbol.builtinAlias == nil, node.origin.recipeID == "symbol:" + symbol.id,
                  node.origin.spans == macroPilotSpans(token.location) else {
                throw ContractError.invalid("Macro symbol binding differs from the actual consumed token")
            }
        }
        var expectedNumber = request.startingEquationNumber ?? 1
        var expectedGenerated: [NodeID] = []
        var generatedNames: [NodeID: String] = [:]
        for (node, spelling, _) in generatedEquationAtoms {
            guard generatedNames.updateValue(spelling, forKey: node) == nil else { throw ContractError.invalid("Duplicate generated equation glyph") }
        }
        for binding in equationBindings {
            guard Int(binding.node.rawValue) < builder.nodes.count,
                  case .table(let rows, let intent) = builder.nodes[Int(binding.node.rawValue)].kind,
                  binding.context.numbered == ["align", "gather", "alignat", "equation"].contains(binding.name),
                  binding.context.rows.count == rows.count + (binding.context.discardedTrailingRow ? 1 : 0),
                  intent.tagsOnLeft == (request.equationTagsOnLeft == true && !intent.rowTags.isEmpty ? true : nil),
                  (binding.name == "standalone" ? intent.standaloneTag == true : (intent.authoredEnvironmentName ?? intent.environment.rawValue) == binding.name),
                  try input.inspectConsumedToken(id: binding.beginID).spelling == (binding.name == "standalone" ? "\\tag" : "\\begin") else {
                throw ContractError.invalid("Equation owner lost its consumed environment")
            }
            for (row, state) in binding.context.rows.enumerated() {
                let tag = intent.rowTags.first { $0.row == row }
                let suppression = intent.rowSuppressions.first { $0.row == row }
                guard (suppression?.tokenIDs ?? []) == state.suppressions.map(\.id),
                      suppression?.discardedTrailing == (row == rows.count ? true : nil) else { throw ContractError.invalid("Equation suppression lost its row") }
                if let suppression {
                    let tokens = try suppression.tokenIDs.map { try input.inspectConsumedToken(id: $0) }
                    guard tokens.allSatisfy({ ["\\notag", "\\nonumber"].contains($0.spelling) }),
                          suppression.origin.spans == tokens.flatMap({ macroPilotSpans($0.location) }),
                          suppression.origin.spans.allSatisfy({ builder.nodes[Int(binding.node.rawValue)].origin.spans.contains($0) }) else {
                        throw ContractError.invalid("Equation suppression lost its source")
                    }
                }
                if let manual = state.manual {
                    guard let tag, tag.kind == .explicit(commandID: manual.command.id, starID: manual.starID),
                          tag.origin.spans == macroPilotSpans(manual.command.location) + (manual.star.map { macroPilotSpans($0.location) } ?? []),
                          Int(tag.label.rawValue) < builder.nodes.count,
                          case .row(let parts) = builder.nodes[Int(tag.label.rawValue)].kind,
                          case .equationTagScope(let contributors, _) = builder.nodes[Int(tag.label.rawValue)].textIntent,
                          contributors == builder.nodes[Int(tag.label.rawValue)].origin.spans,
                          let body = manual.node, Int(body.rawValue) < builder.nodes.count,
                          case .macroBoxScope(let ownerName, let ownerID, _, _, _, _) = builder.nodes[Int(body.rawValue)].textIntent,
                          ownerName == "\\tag", ownerID == manual.command.id,
                          tag.generatedAtoms.count == (manual.starID == nil ? 2 : 0),
                          parts == (manual.starID == nil ? [tag.generatedAtoms[0], body, tag.generatedAtoms[1]] : [body]),
                          try input.inspectConsumedToken(id: manual.command.id).spelling == "\\tag" else {
                        throw ContractError.invalid("Explicit equation tag differs from actual tokens")
                    }
                    if let star = manual.starID, try input.inspectConsumedToken(id: star).spelling != "*" { throw ContractError.invalid("Invalid equation tag star") }
                } else if binding.context.numbered && state.suppressions.isEmpty {
                    guard let tag, tag.kind == .automatic(expectedNumber),
                          tag.origin.spans == macroPilotSpans(try input.inspectConsumedToken(id: binding.beginID).location),
                          Int(tag.label.rawValue) < builder.nodes.count, case .row(let parts) = builder.nodes[Int(tag.label.rawValue)].kind,
                          case .equationTagScope(let contributors, _) = builder.nodes[Int(tag.label.rawValue)].textIntent,
                          contributors == builder.nodes[Int(tag.label.rawValue)].origin.spans,
                          parts == tag.generatedAtoms else { throw ContractError.invalid("Automatic equation number differs from its request") }
                    let (next, overflow) = expectedNumber.addingReportingOverflow(1)
                    guard !overflow else { throw ContractError.limitExceeded("Equation-number counter") }; expectedNumber = next
                } else if tag != nil { throw ContractError.invalid("Unexpected equation tag") }
                if let tag {
                    let expectedText: String
                    switch tag.kind { case .automatic(let n): expectedText = "(" + String(n) + ")"; case .explicit(_, let star): expectedText = star == nil ? "()" : "" }
                    let actualText = tag.generatedAtoms.compactMap { generatedNames[$0] }.joined()
                    guard actualText == expectedText else { throw ContractError.invalid("Equation label glyphs differ from their source") }
                    expectedGenerated += tag.generatedAtoms
                }
            }
        }
        guard expectedGenerated == generatedEquationAtoms.map({ $0.0 }) else { throw ContractError.invalid("Unowned generated equation labels") }
        for (id, spelling, tokenID) in generatedEquationAtoms {
            let token = try input.inspectConsumedToken(id: tokenID)
            guard boundNodes.insert(id).inserted, Int(id.rawValue) < builder.nodes.count,
                  ["\\begin", "\\tag"].contains(token.spelling),
                  case .atom(let text, .text, .ordinary, .normal) = builder.nodes[Int(id.rawValue)].kind,
                  text == spelling,
                  case .equationTagLeaf(let spans, let logical) = builder.nodes[Int(id.rawValue)].textIntent,
                  logical == spelling, spans == macroPilotSpans(token.location),
                  builder.nodes[Int(id.rawValue)].origin.recipeID == "macro-equation-label-glyph",
                  builder.nodes[Int(id.rawValue)].origin.spans == spans else {
                throw ContractError.invalid("Equation-label glyph lost its source binding")
            }
        }
        for binding in macroDotsBindings {
            guard boundNodes.insert(binding.node).inserted, boundTokens.insert(binding.invocationID).inserted,
                  Int(binding.node.rawValue) < builder.nodes.count,
                  let symbol = symbols[Array("\\@cdots".utf8)],
                  try input.inspectConsumedToken(id: binding.invocationID).spelling == "\\cdots" else {
                throw ContractError.invalid("Invalid centered-dots binding")
            }
            let token = try input.inspectConsumedToken(id: binding.invocationID), node = builder.nodes[Int(binding.node.rawValue)]
            guard case .atom = node.kind, node.origin.recipeID == "symbol:" + symbol.id,
                  node.origin.spans == macroPilotSpans(token.location) else {
                throw ContractError.invalid("Centered dots lost the actual invocation origin")
            }
        }
        for binding in macroTextLeafBindings {
            guard boundNodes.insert(binding.node).inserted, boundTokens.insert(binding.tokenID).inserted,
                  Int(binding.node.rawValue) < builder.nodes.count else { throw ContractError.invalid("Duplicate macro text binding") }
            let token = try input.inspectConsumedToken(id: binding.tokenID), node = builder.nodes[Int(binding.node.rawValue)]
            switch (token.location, node.textIntent) {
            case (.authored(let span), .leaf(_, let authored, _)):
                guard authored == span, node.origin.spans == [span] else {
                    throw ContractError.invalid("Macro text leaf lost its actual authored origin")
                }
            case (.generated(let id, _, _, _), .generatedLeaf(_, let recordedID, let contributors, _)):
                guard (compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))),
                      id == binding.tokenID, recordedID == id,
                      contributors == macroPilotSpans(token.location), node.origin.spans == contributors else {
                    throw ContractError.invalid("Macro text leaf lost its actual generated origin")
                }
            case (_, .macroLigatureLeaf(let ids, let contributors, let logical)):
                let tokens = try ids.map { try input.inspectConsumedToken(id: $0) }
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      ids.last == binding.tokenID, Set(ids).count == ids.count,
                      ids.dropLast().allSatisfy({ boundTokens.insert($0).inserted }),
                      TextControlLiteral.ligature(tokens.map(\.spelling).joined()) == logical,
                      contributors == tokens.flatMap({ macroPilotSpans($0.location) }), node.origin.spans == contributors else {
                    throw ContractError.invalid("Text ligature lost its consumed token origins")
                }
            case (_, .macroAccentLeaf(let accent, let commandID, let baseID, let contributors, _)):
                let command = try input.inspectConsumedToken(id: commandID)
                guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                      boundTokens.insert(commandID).inserted, baseID == binding.tokenID,
                      command.spelling == accent.rawValue,
                      contributors == macroPilotSpans(command.location) + macroPilotSpans(token.location),
                      node.origin.spans == contributors else {
                    throw ContractError.invalid("Macro text accent lost its consumed token origins")
                }
            default:
                throw ContractError.invalid("Macro text leaf origin does not match its consumed token")
            }
        }
        for node in builder.nodes {
            if case .atom = node.kind, !boundNodes.contains(node.id) {
                // Fence atoms have their own command-and-delimiter lifecycle
                // binding, verified separately against both actual tokens.
                if macroFencePilotEnabled && node.delimiterIntent != nil { continue }
                // Compound builtin name leaves are validated against their exact
                // replacement and owner in the ordered compoundOperator event.
                if compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                   let name = node.operatorNameAtom, Int(name.owner.rawValue) < builder.nodes.count,
                   let owner = builder.nodes[Int(name.owner.rawValue)].operatorIntent?.definition,
                   owner.kind == .operatorNameBody,
                   (owner.expansion != nil || (owner.id == "\\operatorname" && node.origin.expansions.first?.operatorDefinition?.macroName == "\\plim")) { continue }
                if (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer) && node.negatedRelationIntent != nil { continue }
                throw ContractError.invalid("Macro symbol has no consumed-token binding")
            }
        }
    }

    func macroPilotFailure(_ message: String, input: TextMacroParserCursor, code: Diagnostic.Code = .unsupportedFeature) throws -> TeXFailure {
        guard let token = try input.peek() else {
            let end = request.sources.primary.text.utf8.count
            return .init(code: code, message: message, range: end..<end)
        }
        let spans: [SourceSpan]
        switch token.location {
        case .authored(let span): spans = [span]
        case .generated(_, _, _, let contributors): spans = contributors
        }
        guard let first = spans.first, first.source == request.sources.primary.key else {
            throw ContractError.invalid("Macro diagnostic lacks real source provenance")
        }
        return .init(code: code, message: message, range: first.start..<first.end)
    }

    func appendMacroPilotCenteredDots(invocation: TextMacroParserCursor.Token, future: TextMacroParserCursor.Token?, input: TextMacroParserCursor) throws -> NodeID {
        guard macroCenteredDotsPilotEnabled, invocation.spelling == "\\cdots",
              KaTeX0191Dots.resolve(.centered, expandedNext: nil, expandedNextFamily: nil, future: future?.spelling) == [.centered],
              let symbol = symbols[Array("\\@cdots".utf8)], symbol.builtinAlias == nil else {
            throw ContractError.invalid("Centered dots are outside this finite pilot or require generated spacing")
        }
        let spans = macroPilotSpans(invocation.location)
        guard let first = spans.first, first.source == request.sources.primary.key else { throw ContractError.invalid("Missing actual dots invocation provenance") }
        try input.chargePinnedMacroExpansion(); try input.chargeRetainedSpans(spans.count + 1)
        let node = try lowerSymbol(symbol, origin: .init(spans: spans, recipeID: "symbol:" + symbol.id), diagnosticRange: first.start..<first.end)
        try input.bindCenteredDots(node: node, invocationID: invocation.id, futureID: future?.id)
        macroDotsBindings.append(.init(node: node, invocationID: invocation.id, futureID: future?.id))
        return node
    }

    func appendMacroPilotTextLeaf(token: TextMacroParserCursor.Token, input: TextMacroParserCursor) throws -> NodeID {
        guard macroAuthoredTextPilotEnabled else { throw ContractError.invalid("Text is not selected") }
        let text: String, kind: TextNodeIntent.LeafKind
        if token.spelling == " " { text = "\u{00a0}"; kind = .space }
        else if compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                let literal = TextControlLiteral.resolve(token.spelling) {
            text = literal.logical; kind = literal.kind
        } else if compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                  SharedTextUnicodeV15.accentCommand(for: token.spelling) != nil {
            text = token.spelling; kind = .ordinary
        } else if compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
                  token.spelling.unicodeScalars.count == 1,
                  token.spelling.unicodeScalars.first.map({ SharedTextUnicodeV15.symbolScalars.contains($0.value) || SharedTextUnicodeV15.kaTeXRecipe(for: $0.value) != nil }) == true {
            text = token.spelling; kind = .ordinary
        } else {
            let scalars = token.spelling.unicodeScalars
            guard scalars.count == 1, scalars.allSatisfy({ (48...57).contains($0.value) || (65...90).contains($0.value) || (97...122).contains($0.value) || [33,40,41,43,44,45,46,47,58,59,61,63,91,93].contains($0.value) || ((compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))) && $0.value == 0x00a3) || (compilerRevision == MacroCompilationContract.sharedV7CompilerProducer && SharedTextUnicodeV7.scalars.contains($0.value)) || (compilerRevision == MacroCompilationContract.sharedV8CompilerProducer && SharedTextUnicodeV8.scalars.contains($0.value)) || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer && SharedTextUnicodeV9.scalars.contains($0.value)) || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer && SharedTextUnicodeV10.scalars.contains($0.value)) || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer && SharedTextUnicodeV11.scalars.contains($0.value)) || ((compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))) && SharedTextUnicodeV12.scalars.contains($0.value)) }) else {
                throw ContractError.invalid("Text token is outside the authored ASCII pilot")
            }
            text = token.spelling; kind = .ordinary
        }
        let spans = macroPilotSpans(token.location)
        guard !spans.isEmpty, spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("text contributors") }
        let intent: TextNodeIntent
        switch token.location {
        case .authored(let span): intent = .leaf(kind: kind, authoredSpan: span, logicalText: text)
        case .generated(let id, _, _, _):
            guard (compilerRevision == MacroCompilationContract.sharedV5CompilerProducer || compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer))))))), id == token.id else {
                throw ContractError.invalid("Generated text needs its selected contributor-aware text model")
            }
            intent = .generatedLeaf(kind: kind, tokenID: id, contributors: spans, logicalText: text)
        }
        try input.chargeRetainedSpans(spans.count + 1)
        let node = try builder.append(.atom(text: text, role: .text, atomClass: .ordinary, variant: .normal),
            origin: .init(spans: spans, recipeID: "text-leaf"), textIntent: intent)
        try input.bindTextLeaf(node: node, tokenID: token.id)
        macroTextLeafBindings.append(.init(node: node, tokenID: token.id))
        return node
    }

    func appendMacroPilotLigature(tokens: [TextMacroParserCursor.Token], input: TextMacroParserCursor) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, let last = tokens.last,
              let logical = TextControlLiteral.ligature(tokens.map(\.spelling).joined()) else {
            throw ContractError.invalid("Invalid text ligature")
        }
        let spans = tokens.flatMap { macroPilotSpans($0.location) }
        guard !spans.isEmpty, spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("text ligature contributors") }
        try input.chargeRetainedSpans(spans.count + 1)
        let node = try builder.append(.atom(text: logical, role: .text, atomClass: .ordinary, variant: .normal),
            origin: .init(spans: spans, recipeID: "macro-text-ligature"),
            textIntent: .macroLigatureLeaf(tokenIDs: tokens.map(\.id), contributors: spans, logicalText: logical))
        try input.bindTextLeaf(node: node, tokenID: last.id)
        macroTextLeafBindings.append(.init(node: node, tokenID: last.id))
        return node
    }

    func appendMacroPilotAccent(command: TextMacroParserCursor.Token, base: TextMacroParserCursor.Token,
                                accent: TextAccentCommand, input: TextMacroParserCursor) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
              let scalar = UnicodeScalar(accent.logicalCombiningScalar) else {
            throw ContractError.invalid("Unsupported text accent")
        }
        let baseText = TextControlLiteral.resolve(base.spelling)?.logical ?? base.spelling
        let logical = baseText + String(scalar)
        guard SharedTextUnicodeV15.accentCommand(for: logical) == accent else {
            throw ContractError.invalid("Text accent requires one selected base")
        }
        let spans = macroPilotSpans(command.location) + macroPilotSpans(base.location)
        guard !spans.isEmpty, spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("text accent contributors") }
        try input.chargeRetainedSpans(spans.count + 1)
        let node = try builder.append(.atom(text: logical, role: .text, atomClass: .ordinary, variant: .normal),
            origin: .init(spans: spans, recipeID: "macro-text-accent"),
            textIntent: .macroAccentLeaf(command: accent, commandID: command.id, baseID: base.id, contributors: spans, logicalText: logical))
        try input.bindTextLeaf(node: node, tokenID: base.id)
        macroTextLeafBindings.append(.init(node: node, tokenID: base.id))
        return node
    }

    func appendMacroPilotAccentPrimitive(command: TextMacroParserCursor.Token, body: NodeID,
                                          input: TextMacroParserCursor, style: TextStyleIntent) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
              let accent = TextAccentCommand(rawValue: command.spelling), Int(body.rawValue) < builder.nodes.count,
              case .macroScope(_, let baseID, let openingID, let closingID, _, _) = builder.nodes[Int(body.rawValue)].textIntent else {
            throw ContractError.invalid("Primitive accent needs its actual text-style argument")
        }
        let spans = macroPilotSpans(command.location) + builder.nodes[Int(body.rawValue)].origin.spans
        guard !spans.isEmpty, spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("accent contributors") }
        try input.chargeRetainedSpans(spans.count + 1)
        let node = try builder.append(.row([body]), origin: .init(spans: spans, recipeID: "macro-text-accent-primitive"),
            textIntent: .macroAccentPrimitive(command: accent, commandID: command.id, baseCommandID: baseID,
                openingID: openingID, closingID: closingID, contributors: spans, effectiveStyle: style))
        try input.bindTextScope(node: node, commandID: command.id, openingID: openingID, closingID: closingID, allowAccent: true)
        macroTextScopeBindings.append(.init(node: node, commandID: command.id, openingID: openingID, closingID: closingID))
        return node
    }

    func appendMacroPilotTextGroup(origin: TextMacroParserCursor.ArgumentOrigin, children: [NodeID], input: TextMacroParserCursor) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
              origin.braceTokenIDs.count == 2, origin.outerBraces.count == 2 else { throw ContractError.invalid("Text group requires its actual braces") }
        let spans = macroPilotSpans(origin.outerBraces[0]) + macroPilotSpans(origin.outerBraces[1])
        guard !spans.isEmpty, spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("text group contributors") }
        try input.chargeRetainedSpans(spans.count + children.count)
        let node = try builder.append(.row(children), origin: .init(spans: spans, recipeID: "macro-text-group"),
            textIntent: .macroTextGroup(openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1], contributors: spans))
        try input.bindTextScope(node: node, commandID: origin.braceTokenIDs[0], openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1], allowGroup: true)
        macroTextScopeBindings.append(.init(node: node, commandID: origin.braceTokenIDs[0], openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1]))
        return node
    }

    func appendMacroPilotTextAccentScope(command: TextMacroParserCursor.Token, origin: TextMacroParserCursor.ArgumentOrigin,
                                         children: [NodeID], input: TextMacroParserCursor, style: TextStyleIntent) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
              let accent = TextAccentCommand(rawValue: command.spelling), origin.braceTokenIDs.count == 2,
              origin.outerBraces.count == 2 else { throw ContractError.invalid("Grouped accent needs its actual argument braces") }
        let contributors = macroPilotSpans(command.location) + macroPilotSpans(origin.outerBraces[0]) + macroPilotSpans(origin.outerBraces[1])
        guard !contributors.isEmpty, contributors.count <= request.budgets.tokens else { throw ContractError.limitExceeded("accent contributors") }
        try input.chargeRetainedSpans(contributors.count + children.count)
        let node = try builder.append(.row(children), origin: .init(spans: contributors, recipeID: "macro-text-accent-scope"),
            textIntent: .macroAccentScope(command: accent, commandID: command.id, openingID: origin.braceTokenIDs[0],
                                          closingID: origin.braceTokenIDs[1], contributors: contributors, effectiveStyle: style))
        try input.bindTextScope(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1], allowAccent: true)
        macroTextScopeBindings.append(.init(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1]))
        return node
    }

    func appendMacroBoxTextScope(command: TextMacroParserCursor.Token, origin: TextMacroParserCursor.ArgumentOrigin,
                                 children: [NodeID], input: TextMacroParserCursor, style: TextStyleIntent) throws -> NodeID {
        guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer,
              ["\\colorbox", "\\fcolorbox", "\\fbox", "\\sout", "\\tag", "\\angl"].contains(command.spelling),
              origin.braceTokenIDs.count == 2 || origin.singleTokenID != nil else {
            throw ContractError.invalid("Color box requires an actual text argument")
        }
        let argumentIDs = origin.braceTokenIDs.count == 2 ? origin.braceTokenIDs : [origin.singleTokenID!, origin.singleTokenID!]
        let locations = origin.braceTokenIDs.count == 2 ? origin.outerBraces : origin.singleLocation.map { [$0] } ?? []
        let spans = macroPilotSpans(command.location) + locations.flatMap(macroPilotSpans)
        try input.chargeRetainedSpans(spans.count + children.count)
        let node = try builder.append(.row(children), origin: .init(spans: spans, recipeID: "macro-color-box-text"), mathStyle: .text,
            textIntent: .macroBoxScope(command: command.spelling, commandID: command.id, openingID: argumentIDs[0],
                                       closingID: argumentIDs[1], contributors: spans, effectiveStyle: style))
        try input.bindTextScope(node: node, commandID: command.id, openingID: argumentIDs[0], closingID: argumentIDs[1], allowBox: true)
        macroTextScopeBindings.append(.init(node: node, commandID: command.id, openingID: argumentIDs[0], closingID: argumentIDs[1]))
        return node
    }

    func appendMacroPilotTextScope(command: TextMacroParserCursor.Token, origin: TextMacroParserCursor.ArgumentOrigin,
                                   children: [NodeID], input: TextMacroParserCursor, outerStyle: TextStyleIntent = .init()) throws -> NodeID {
        if compilerRevision == MacroCompilationContract.sharedV6CompilerProducer || compilerRevision == MacroCompilationContract.sharedV7CompilerProducer || compilerRevision == MacroCompilationContract.sharedV8CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV9CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV10CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV11CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV12CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV13CompilerProducer || (compilerRevision == MacroCompilationContract.sharedV14CompilerProducer || compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)))))) {
            guard macroAuthoredTextPilotEnabled, let style = TextStyleCommand(rawValue: command.spelling),
                  origin.braceTokenIDs.count == 2, origin.outerBraces.count == 2 else {
                throw ContractError.invalid("Macro text requires actual command and braces")
            }
            let contributors = macroPilotSpans(command.location) + macroPilotSpans(origin.outerBraces[0]) + macroPilotSpans(origin.outerBraces[1])
            guard !contributors.isEmpty, contributors.count <= request.budgets.tokens else { throw ContractError.limitExceeded("text owner contributors") }
            try input.chargeRetainedSpans(contributors.count + children.count)
            let node = try builder.append(.row(children), origin: .init(spans: contributors, recipeID: "macro-text-owner"),
                textIntent: .macroScope(command: style, commandID: command.id, openingID: origin.braceTokenIDs[0],
                                        closingID: origin.braceTokenIDs[1], contributors: contributors, effectiveStyle: outerStyle.applying(style)))
            try input.bindTextScope(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1], allowStyled: true)
            macroTextScopeBindings.append(.init(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1]))
            return node
        }
        guard macroAuthoredTextPilotEnabled, command.spelling == "\\text", case .authored(let commandSpan) = command.location,
              origin.braceTokenIDs.count == 2, origin.outerBraces.count == 2,
              case .authored(let opening) = origin.outerBraces[0], case .authored(let closing) = origin.outerBraces[1],
              commandSpan.source == opening.source, opening.source == closing.source, opening.start >= commandSpan.end, closing.end >= opening.start else {
            throw ContractError.invalid("Text pilot requires actual authored command and braced argument")
        }
        try input.chargeRetainedSpans(2 + children.count)
        let argumentSpan = try request.sources.primary.span(opening.start..<closing.end)
        let whole = try request.sources.primary.span(commandSpan.start..<closing.end)
        let node = try builder.append(.row(children), origin: .init(spans: [whole], recipeID: "text-owner"),
            textIntent: .scope(command: .text, commandSpan: commandSpan, argumentSpan: argumentSpan,
                               effectiveStyle: TextStyleIntent().applying(.text)))
        try input.bindTextScope(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1])
        macroTextScopeBindings.append(.init(node: node, commandID: command.id, openingID: origin.braceTokenIDs[0], closingID: origin.braceTokenIDs[1]))
        return node
    }

    func appendMacroPilotRow(_ children: [NodeID], input: TextMacroParserCursor) throws -> NodeID {
        var count = 0
        for id in children {
            let next = builder.nodes[Int(id.rawValue)].origin.spans.count
            guard next <= request.budgets.tokens - count else { throw ContractError.limitExceeded("macro row provenance") }
            count += next
        }
        var emptyGroupLocations: [TextMacroFrontendState.ParserLocation] = []
        if children.isEmpty, let origin = input.currentArgumentOrigin {
            emptyGroupLocations = origin.bracketLocations + origin.outerBraces
            if emptyGroupLocations.isEmpty, let single = origin.singleLocation { emptyGroupLocations = [single] }
        }
        for location in emptyGroupLocations {
            let next = macroPilotSpans(location).count
            guard next <= request.budgets.tokens - count else { throw ContractError.limitExceeded("macro empty-group provenance") }
            count += next
        }
        // Charge before retaining the combined original contributors.
        try input.chargeRetainedSpans(max(count, 1))
        var spans: [SourceSpan] = []
        if children.isEmpty, emptyGroupLocations.isEmpty {
            spans = [try request.sources.primary.span(0..<request.sources.primary.text.utf8.count)]
        } else if children.isEmpty {
            for location in emptyGroupLocations { spans.append(contentsOf: macroPilotSpans(location)) }
        } else { for id in children { spans.append(contentsOf: builder.nodes[Int(id.rawValue)].origin.spans) } }
        return try builder.append(.row(children), origin: .init(spans: spans, recipeID: "row"))
    }

    func appendMacroPilotScripts(base: NodeID, lower: NodeID?, upper: NodeID?,
                                 attachments: [(TextMacroFrontendState.ParserLocation, NodeID)],
                                 lowerMarkerID: UInt32?, upperMarkerID: UInt32?, input: TextMacroParserCursor) throws -> NodeID {
        var spans = builder.nodes[Int(base.rawValue)].origin.spans
        for (marker, child) in attachments {
            let markerSpans = macroPilotSpans(marker), childSpans = builder.nodes[Int(child.rawValue)].origin.spans
            guard spans.count <= request.budgets.tokens, markerSpans.count <= request.budgets.tokens - spans.count,
                  childSpans.count <= request.budgets.tokens - spans.count - markerSpans.count else {
                throw ContractError.limitExceeded("macro script provenance")
            }
            spans.append(contentsOf: markerSpans); spans.append(contentsOf: childSpans)
        }
        try input.chargeRetainedSpans(spans.count)
        var placement: AttachmentPlacement = .side
        if macroOperatorPilotEnabled, builder.nodes[Int(base.rawValue)].operatorIntent != nil { placement = .operatorDefault }
        if macroBracePilotEnabled, let kind = builder.nodes[Int(base.rawValue)].decorationIntent?.kind, kind.recipe == .brace {
            guard lower == nil || upper == nil else { throw ContractError.invalid("Mixed brace scripts await distinct macro attachment provenance") }
            if (kind.placement == .above && upper != nil) || (kind.placement == .below && lower != nil) { placement = .limits }
        }
        let node = try builder.append(.scripts(base: base, lower: lower, upper: upper, placement: placement),
                                      origin: .init(spans: spans, recipeID: "scripts"))
        try input.bindScripts(node: node, lower: lowerMarkerID, upper: upperMarkerID)
        return node
    }

    func appendMacroPilotStructure(command: TextMacroParserCursor.Token, children: [NodeID], input: TextMacroParserCursor) throws -> NodeID {
        var spans = macroPilotSpans(command.location)
        for child in children {
            let next = builder.nodes[Int(child.rawValue)].origin.spans
            guard spans.count <= request.budgets.tokens, next.count <= request.budgets.tokens - spans.count else {
                throw ContractError.limitExceeded("macro structure provenance")
            }
            spans.append(contentsOf: next)
        }
        try input.chargeRetainedSpans(spans.count)
        let kind: NotationKind
        let intent: GeneralizedFractionIntent?
        let recipe: String
        switch (command.spelling, children.count) {
        case ("\\frac", 2):
            kind = .fraction(numerator: children[0], denominator: children[1], style: .inherited, bar: true)
            intent = nil; recipe = "macro-structure:" + command.spelling
        case ("\\sqrt", 1):
            kind = .radical(radicand: children[0], index: nil)
            intent = nil; recipe = "macro-structure:" + command.spelling
        case ("\\sqrt", 2) where macroExtendedStructuresEnabled:
            kind = .radical(radicand: children[1], index: children[0])
            intent = nil; recipe = "macro-structure:" + command.spelling
        default:
            guard compilerRevision == MacroCompilationContract.sharedV15CompilerProducer, children.count == 2,
                  command.spelling.hasPrefix("\\"),
                  let fraction = FeatureFractionCommand(rawValue: String(command.spelling.dropFirst())),
                  fraction.isPrimary || fraction == .cfrac, featureSelection?.admits(fraction) == true else {
                throw ContractError.invalid("Invalid selected macro structure")
            }
            try input.chargeFeatureWork()
            let style: FeatureFractionStyle = [.dfrac, .dbinom, .cfrac].contains(fraction) ? .display
                : [.tfrac, .tbinom].contains(fraction) ? .text : .inherited
            let binomial = [.binom, .dbinom, .tbinom].contains(fraction)
            let thickness: FractionThickness = binomial ? .none : .defaultRule
            let provenance: MacroFractionSourceProvenance? = fraction == .cfrac
                ? .init(commandTokenID: command.id, commandOrigin: .init(spans: macroPilotSpans(command.location)), arguments: [
                    .init(role: .numerator, origin: builder.nodes[Int(children[0].rawValue)].origin),
                    .init(role: .denominator, origin: builder.nodes[Int(children[1].rawValue)].origin)]) : nil
            intent = .init(command: fraction, style: style, thickness: thickness,
                           leftDelimiterID: binomial ? "(" : nil, rightDelimiterID: binomial ? ")" : nil,
                           macroProvenance: provenance)
            kind = .fraction(numerator: children[0], denominator: children[1], style: style.legacyStyle, bar: thickness.hasBar)
            recipe = FeatureContract.fractionRecipeID(fraction)
        }
        let node = try builder.append(kind, origin: .init(spans: spans, recipeID: recipe), generalizedFractionIntent: intent)
        try input.bindStructure(node: node, commandID: command.id)
        return node
    }

    func appendMacroPilotInfix(command: TextMacroParserCursor.Token, fraction: FeatureFractionCommand,
                               numerator: [NodeID], denominator: [NodeID], size: (MacroFractionArgument, FeatureLength)? = nil,
                               input: TextMacroParserCursor) throws -> NodeID {
        guard featureSelection?.admits(fraction) == true, [.over, .choose, .atop, .brace, .brack, .above].contains(fraction),
              (fraction == .above) == (size != nil),
              let anchor = macroPilotSpans(command.location).first else {
            throw ContractError.invalid("Invalid macro infix fraction")
        }
        func side(_ nodes: [NodeID]) throws -> NodeID {
            if nodes.count == 1 { return nodes[0] }
            if nodes.isEmpty {
                try input.chargeRetainedSpans(1)
                return try builder.append(.row([]), origin: .init(spans: [request.sources.primary.span(anchor.start..<anchor.start)], recipeID: "row"))
            }
            return try appendMacroPilotRow(nodes, input: input)
        }
        let leftNode = try side(numerator), rightNode = try side(denominator)
        let spans = builder.nodes[Int(leftNode.rawValue)].origin.spans + macroPilotSpans(command.location) + (size?.0.spans ?? []) + builder.nodes[Int(rightNode.rawValue)].origin.spans
        guard spans.count <= request.budgets.tokens else { throw ContractError.limitExceeded("macro infix provenance") }
        try input.chargeRetainedSpans(spans.count); try input.chargeFeatureWork()
        let thickness: FractionThickness = fraction == .over ? .defaultRule : fraction == .above ? .explicit(size!.1) : .none
        let left = fraction == .choose ? "(" : fraction == .brace ? "\\{" : fraction == .brack ? "[" : nil
        let right = fraction == .choose ? ")" : fraction == .brace ? "\\}" : fraction == .brack ? "]" : nil
        var arguments: [FractionArgumentSource] = []
        if let size { arguments.append(.init(role: .thickness, origin: .init(spans: size.0.spans))) }
        arguments += [.init(role: .numerator, origin: builder.nodes[Int(leftNode.rawValue)].origin),
                      .init(role: .denominator, origin: builder.nodes[Int(rightNode.rawValue)].origin)]
        let provenance = MacroFractionSourceProvenance(commandTokenID: command.id,
            commandOrigin: .init(spans: macroPilotSpans(command.location)), arguments: arguments,
            metadataTokenIDs: size.map { [$0.0.ids] } ?? [])
        let intent = GeneralizedFractionIntent(command: fraction, style: .inherited, thickness: thickness,
                                               thicknessOrigin: size.map { .init(spans: $0.0.spans) },
                                               leftDelimiterID: left, rightDelimiterID: right, macroProvenance: provenance)
        let node = try builder.append(.fraction(numerator: leftNode, denominator: rightNode, style: .inherited, bar: thickness.hasBar),
                                      origin: .init(spans: spans, recipeID: FeatureContract.fractionRecipeID(fraction)), generalizedFractionIntent: intent)
        try input.bindStructure(node: node, commandID: command.id)
        if let size { macroFractionMetadata[node] = size.0.ids }
        return node
    }

    func appendMacroPilotGeneralFraction(command: TextMacroParserCursor.Token, numerator: NodeID, denominator: NodeID,
                                         intent: GeneralizedFractionIntent, metadata: [MacroFractionArgument],
                                         input: TextMacroParserCursor) throws -> NodeID {
        let ids = metadata.flatMap(\.ids)
        let spans = macroPilotSpans(command.location) + metadata.flatMap(\.spans)
            + (intent.macroProvenance?.parsedDelimiterOrigins?.flatMap(\.spans) ?? [])
            + builder.nodes[Int(numerator.rawValue)].origin.spans + builder.nodes[Int(denominator.rawValue)].origin.spans
        guard metadata.count == 4, !ids.isEmpty, ids.count <= request.budgets.tokens, spans.count <= request.budgets.tokens else {
            throw ContractError.limitExceeded("macro generalized fraction provenance")
        }
        try input.chargeRetainedSpans(spans.count); try input.chargeFeatureWork()
        let node = try builder.append(.fraction(numerator: numerator, denominator: denominator, style: intent.style.legacyStyle, bar: intent.thickness.hasBar),
                                      origin: .init(spans: spans, recipeID: FeatureContract.fractionRecipeID(.genfrac)), generalizedFractionIntent: intent)
        macroFractionMetadata[node] = ids
        try input.bindStructure(node: node, commandID: command.id)
        return node
    }

    func macroPilotSpans(_ location: TextMacroFrontendState.ParserLocation) -> [SourceSpan] {
        switch location {
        case .authored(let span): [span]
        case .generated(_, _, _, let contributors): contributors
        }
    }

    func appendMacroPilotArgument(_ body: NodeID, origin: TextMacroParserCursor.ArgumentOrigin,
                                  input: TextMacroParserCursor) throws -> NodeID {
        if origin.bracketLocations.isEmpty, origin.outerBraces.count == 2 {
            return try appendMacroPilotGroup(body, origin: origin, input: input)
        }
        var prefix: [SourceSpan] = [], suffix: [SourceSpan] = []
        if origin.bracketLocations.count == 2 {
            prefix += macroPilotSpans(origin.bracketLocations[0]); suffix += macroPilotSpans(origin.bracketLocations[1])
            if origin.outerBraces.count == 2 {
                prefix += macroPilotSpans(origin.outerBraces[0]); suffix = macroPilotSpans(origin.outerBraces[1]) + suffix
            }
        }
        let bodySpans = builder.nodes[Int(body.rawValue)].origin.spans
        guard prefix.count <= request.budgets.tokens, bodySpans.count <= request.budgets.tokens - prefix.count,
              suffix.count <= request.budgets.tokens - prefix.count - bodySpans.count else {
            throw ContractError.limitExceeded("macro argument provenance")
        }
        try input.chargeRetainedSpans(prefix.count + bodySpans.count + suffix.count)
        return try builder.append(.group(body), origin: .init(spans: prefix + bodySpans + suffix, recipeID: "math-group"))
    }

    func appendMacroPilotGroup(_ body: NodeID, origin: TextMacroParserCursor.ArgumentOrigin,
                               input: TextMacroParserCursor) throws -> NodeID {
        guard origin.outerBraces.count == 2 else { throw ContractError.invalid("Macro group needs two real braces") }
        let bodySpans = builder.nodes[Int(body.rawValue)].origin.spans
        let first = macroPilotSpans(origin.outerBraces[0]), last = macroPilotSpans(origin.outerBraces[1])
        guard first.count <= request.budgets.tokens, bodySpans.count <= request.budgets.tokens - first.count,
              last.count <= request.budgets.tokens - first.count - bodySpans.count else {
            throw ContractError.limitExceeded("macro group provenance")
        }
        try input.chargeRetainedSpans(first.count + bodySpans.count + last.count)
        return try builder.append(.group(body), origin: .init(spans: first + bodySpans + last, recipeID: "math-group"))
    }

    func text(at index: Int) -> String { tokenTape.spellings[index] }
    /// Reuse this parser's exact authored lexer output; this does not activate macro parsing.
    func makeMacroState() throws -> TextMacroFrontendState {
        try request.sources.validate(budgets: request.budgets)
        let state = try TextMacroFrontendState(source: request.sources.primary, budgets: request.budgets, parserTape: tokenTape)
        try state.installCallerDefinitions(request.sources.definitions, budgets: request.budgets)
        return state
    }
    /// Construct lazy request-local input from this parser's exact tape. This
    /// does not activate macros or advance the existing parser cursor.
    func makeMacroCursor(builtinControls: Bool = false) throws -> TextMacroParserCursor {
        guard ownedMacroCursor == nil, cursor == 0, limit == tokens.count else {
            throw ContractError.invalid("Macro input requires an unconsumed parser tape and one cursor")
        }
        let result = try TextMacroParserCursor(state: makeMacroState(), builtinControls: builtinControls,
            textBuiltinControls: builtinControls && compilerRevision == MacroCompilationContract.sharedV15CompilerProducer)
        ownedMacroCursor = result
        return result
    }
    func ownsMacroCursor(_ candidate: TextMacroParserCursor) -> Bool { ownedMacroCursor === candidate }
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
