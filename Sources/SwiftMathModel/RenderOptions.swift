/// KaTeX's render options (https://katex.org/docs/options), shared by every
/// output. The display mode and the budgets are separate parameters.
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

    public init(macros: [String: String] = [:], throwOnError: Bool = true, errorColor: String = "#cc0000",
                provenance: Bool = false, trust: TrustPolicy = .none) {
        self.macros = macros; self.throwOnError = throwOnError; self.errorColor = errorColor
        self.provenance = provenance; self.trust = trust
    }

    /// Checks what a request cannot carry: a macro name that is not one
    /// control sequence or character, or a colour that is not hexadecimal.
    public func validate() throws {
        for name in macros.keys {
            let isControl = name.hasPrefix("\\") && name.count > 1
                && (name.dropFirst().allSatisfy { $0.isASCII && $0.isLetter || $0 == "@" } || name.count == 2)
            guard isControl || name.count == 1 else {
                throw ContractError.invalid("Macro name is not a control sequence: " + name)
            }
        }
        guard Self.hexColor(errorColor) != nil else { throw ContractError.invalid("errorColor is not #rgb or #rrggbb") }
        for command in trust.commands where !TrustPolicy.commands.contains(command) {
            throw ContractError.invalid("Not a command that needs trust: " + command)
        }
    }

    /// The colour as `#rrggbb`, or nil.
    package static func hexColor(_ text: String) -> String? {
        guard text.hasPrefix("#"), text.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
        let digits = text.dropFirst().lowercased()
        switch digits.count {
        case 6: return "#" + digits
        case 3: return "#" + digits.map { "\($0)\($0)" }.joined()
        default: return nil
        }
    }
}
