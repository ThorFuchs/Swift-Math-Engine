/// KaTeX's render options (https://katex.org/docs/options), shared by every
/// output. The display mode and the budgets are separate parameters.
///
/// There is no `strict` option. KaTeX's non-strict constructs that SwiftMath
/// implements, such as a trailing `%` comment, are accepted without a
/// warning, as with KaTeX's `strict: "ignore"`. Accented Unicode letters in
/// math mode (an `é` outside `\text`) are rejected as unsupported, where
/// KaTeX's default accepts them with a warning.
public struct RenderOptions: Sendable, Hashable {
    /// Macros available to every formula, as in KaTeX's `macros`: a name such
    /// as `\RR` and its replacement text, with `#1` to `#9` for arguments.
    /// They behave like KaTeX's own builtins: a definition in the source of
    /// the same name takes precedence, and they expand after the source's
    /// own definitions.
    public var macros: [String: String]
    /// When false, a formula whose source does not compile renders as its
    /// source text in `errorColor` instead of throwing; the error is still
    /// reported in the result's diagnostics.
    public var throwOnError: Bool
    /// A `#rgb` or `#rrggbb` colour for a failed formula and for commands
    /// that need `trust`.
    public var errorColor: String
    /// MathML only: keep the source span and node id of every element
    /// (`data-origin`, `data-node`) and the classification attributes.
    public var provenance: Bool
    /// Which of `\href`, `\url` and the `\html…` commands take effect;
    /// none by default, as in KaTeX. A trusted link becomes an `href` in
    /// MathML; the native outputs draw its body.
    public var trust: TrustPolicy
    /// `\color{c}` takes an argument, as `\textcolor{c}{…}` does, instead
    /// of colouring the rest of its group.
    public var colorIsTextColor: Bool
    /// Every size written in the source, as in `\rule{500em}{500em}`, is at
    /// most this many ems; infinity leaves sizes unbounded.
    public var maxSize: Double
    /// The least thickness, in ems, of fraction bars, the radical's line,
    /// over- and underlines, table rules and box borders.
    public var minRuleThickness: Double
    /// Equation numbers and tags on the left instead of the right.
    public var leqno: Bool
    /// A displayed formula with a tag stands flush left instead of
    /// centred. Without a tag the image is as wide as the formula, and its
    /// placement is the host's.
    public var fleqn: Bool
    /// The most macro expansions in one formula, KaTeX's guard against
    /// recursive macros such as `\def\a{\a}\a`. nil removes KaTeX's limit;
    /// the budgets' `expansionSteps` still stops a runaway expansion.
    /// A limit above that budget raises the budget to match.
    public var maxExpand: Int?
    /// The formula's outermost level is the global group, as in KaTeX:
    /// `\def` and `\newcommand` outside any group then define globally, as
    /// `\gdef` always does. A result's `macros` carries the global
    /// definitions on, to be passed to the next formula.
    public var globalGroup: Bool

    /// Options with KaTeX's defaults, except where an argument is given.
    ///
    /// - Parameters:
    ///   - macros: Macros for every formula, such as `[#"\RR"#: #"\mathbb{R}"#]`.
    ///   - throwOnError: False draws a formula that does not compile as its
    ///     source text in `errorColor` instead of throwing.
    ///   - errorColor: A `#rgb` or `#rrggbb` colour for errors.
    ///   - provenance: MathML only: keep each element's source span and node id.
    ///   - trust: Which of `\href`, `\url` and the `\html…` commands take effect.
    ///   - colorIsTextColor: `\color` takes an argument, as `\textcolor` does.
    ///   - maxSize: The largest size written in the source, in ems.
    ///   - minRuleThickness: The least thickness of bars, lines and borders, in ems.
    ///   - leqno: Equation numbers and tags on the left.
    ///   - fleqn: A tagged displayed formula flush left.
    ///   - maxExpand: The most macro expansions in one formula, or `nil` for
    ///     no limit beyond the budgets.
    ///   - globalGroup: Definitions outside any group are global.
    public init(macros: [String: String] = [:], throwOnError: Bool = true, errorColor: String = "#cc0000",
                provenance: Bool = false, trust: TrustPolicy = .none, colorIsTextColor: Bool = false,
                maxSize: Double = .infinity, minRuleThickness: Double = 0, leqno: Bool = false, fleqn: Bool = false,
                maxExpand: Int? = 1_000, globalGroup: Bool = false) {
        self.macros = macros; self.throwOnError = throwOnError; self.errorColor = errorColor
        self.provenance = provenance; self.trust = trust; self.colorIsTextColor = colorIsTextColor
        self.maxSize = maxSize; self.minRuleThickness = minRuleThickness; self.leqno = leqno; self.fleqn = fleqn
        self.maxExpand = maxExpand; self.globalGroup = globalGroup
    }

    /// The caller's macros with a formula's global definitions, which take
    /// their place: what KaTeX leaves in its macros object after a render.
    package func macros(adding definitions: [String: String]) -> [String: String] {
        macros.merging(definitions) { _, defined in defined }
    }

    /// The settings the notation carries to the layouts. As in KaTeX's
    /// Settings, a negative maxSize or minRuleThickness counts as zero.
    package var layoutSettings: LayoutSettings {
        .init(maxSize: maxSize == .infinity ? nil : Swift.max(0, maxSize), minRuleThickness: Swift.max(0, minRuleThickness),
              leqno: leqno, fleqn: fleqn)
    }

    /// The macros the formula sees: with colorIsTextColor, KaTeX's Parser
    /// defines \color as \textcolor unless a macro of that name is given.
    package var effectiveMacros: [String: String] {
        guard colorIsTextColor, macros["\\color"] == nil else { return macros }
        return macros.merging(["\\color": "\\textcolor"]) { own, _ in own }
    }

    /// Checks what a request cannot carry: a macro name that is not one
    /// control sequence or character, or a colour that is not hexadecimal.
    /// The engines call it before a render.
    ///
    /// - Throws: ``ContractError/invalid(_:)`` naming the first option that
    ///   is out of range.
    public func validate() throws {
        for name in macros.keys {
            let isControl = name.hasPrefix("\\") && name.count > 1
                && (name.dropFirst().allSatisfy { $0.isASCII && $0.isLetter || $0 == "@" } || name.count == 2)
            guard isControl || name.count == 1 else {
                throw ContractError.invalid("Macro name is not a control sequence: " + name)
            }
        }
        guard (maxExpand ?? 0) >= 0 else { throw ContractError.invalid("maxExpand must not be negative") }
        guard Self.hexColor(errorColor) != nil else { throw ContractError.invalid("errorColor is not #rgb or #rrggbb") }
        guard !maxSize.isNaN, !minRuleThickness.isNaN, minRuleThickness.isFinite else {
            throw ContractError.invalid("maxSize and minRuleThickness must be numbers")
        }
        for command in trust.commands where !TrustPolicy.trustableCommands.contains(command) {
            throw ContractError.invalid("Not a command that needs trust: " + command)
        }
    }

    /// The colour as `#rrggbb`, or nil.
    package static func hexColor(_ text: String) -> String? {
        // ASCII only: Character.isHexDigit also accepts fullwidth digits.
        guard text.hasPrefix("#"), text.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        let digits = text.dropFirst().lowercased()
        switch digits.count {
        case 6: return "#" + digits
        case 3: return "#" + digits.map { "\($0)\($0)" }.joined()
        default: return nil
        }
    }
}

extension CompileRequest {
    /// A request for one source with the render options' macros, trust,
    /// error colour and layout settings.
    package init(sources: SourceArchive, registry: RegistryIdentity, mode: MathMode, budgets: EngineBudgets = .init(),
                 options: RenderOptions) throws {
        // A maxExpand above the expansion budget raises the budget, so the
        // option alone allows deeper expansion.
        var budgets = budgets
        if let maxExpand = options.maxExpand { budgets.expansionSteps = Swift.max(budgets.expansionSteps, maxExpand) }
        try self.init(sources: sources, registry: registry, mode: mode, budgets: budgets, macros: options.effectiveMacros,
                      trust: options.trust, errorColor: options.errorColor, layout: options.layoutSettings,
                      maxExpand: options.maxExpand ?? .max, globalGroup: options.globalGroup)
    }
}
