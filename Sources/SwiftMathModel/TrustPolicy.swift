/// KaTeX's `trust` option (https://katex.org/docs/options): which of the
/// commands that reach outside the formula may take effect. An untrusted
/// command draws its name in the error colour and drops its arguments, as
/// KaTeX does by default.
///
/// KaTeX accepts a function of the command's context; this policy is that
/// function's usual form as data: a set of commands and, for `\href` and
/// `\url`, a set of allowed URL protocols.
public struct TrustPolicy: Sendable, Hashable, Codable {
    /// The commands a policy can trust. `\includegraphics` is not among
    /// them: an image cannot be drawn, so it stays untrusted.
    public static let trustableCommands: Set<String> = ["\\href", "\\url", "\\htmlClass", "\\htmlId", "\\htmlStyle", "\\htmlData"]

    /// The trusted commands, each one of ``trustableCommands``.
    public var commands: Set<String>
    /// For `\href` and `\url`: the allowed protocols in lower case, with
    /// `_relative` for a URL without one. Nil allows every valid protocol.
    public var protocols: Set<String>?

    /// A policy that trusts some commands and, for links, some protocols.
    ///
    /// ```swift
    /// let policy = TrustPolicy(commands: [#"\href"#], protocols: ["https"])
    /// ```
    ///
    /// - Parameters:
    ///   - commands: The trusted commands, each one of ``trustableCommands``.
    ///   - protocols: For `\href` and `\url`: the allowed protocols in lower
    ///     case, with `_relative` for a URL without one; `nil` allows every
    ///     valid protocol.
    public init(commands: Set<String>, protocols: Set<String>? = nil) {
        self.commands = commands; self.protocols = protocols
    }

    /// KaTeX's default: nothing is trusted.
    public static let none = TrustPolicy(commands: [])
    /// KaTeX's `trust: true`: every command, every valid protocol.
    public static let all = TrustPolicy(commands: trustableCommands)
    /// Links to the web and to mail, and relative links.
    public static let links = TrustPolicy(commands: ["\\href", "\\url"], protocols: ["http", "https", "mailto", "_relative"])

    /// KaTeX's Settings.isTrusted: a URL whose protocol cannot be read is
    /// never trusted.
    package func allows(_ command: String, url: String? = nil) -> Bool {
        guard commands.contains(command) else { return false }
        guard let url else { return true }
        guard let scheme = Self.protocol(of: url) else { return false }
        return protocols?.contains(scheme) ?? true
    }

    /// KaTeX's protocolFromUrl (src/utils.ts): the lower-cased protocol,
    /// `_relative` when there is none, nil when it is malformed or written
    /// with an encoded colon.
    package static func `protocol`(of url: String) -> String? {
        var scalars = Array(url.unicodeScalars)
        scalars.removeFirst(scalars.prefix { $0.value <= 0x20 }.count)
        let lower = scalars.map { Character($0).lowercased() }
        func colon(at index: Int) -> (encoded: Bool, found: Bool) {
            if lower[index] == ":" { return (false, true) }
            let rest = lower[index...].joined()
            if rest.hasPrefix("&colon") { return (true, true) }
            for (prefix, digits) in [("&#x", "3a"), ("&#", "58")] where rest.hasPrefix(prefix) {
                let tail = rest.dropFirst(prefix.count).drop { $0 == "0" }
                if tail.hasPrefix(digits) { return (true, true) }
            }
            return (false, false)
        }
        for index in scalars.indices {
            let found = colon(at: index)
            if found.found {
                guard !found.encoded else { return nil }
                let scheme = String(String.UnicodeScalarView(scalars[..<index]))
                guard let first = scheme.unicodeScalars.first, first.isASCIILetter,
                      scheme.unicodeScalars.allSatisfy({ $0.isASCIILetter || ("0"..."9").contains($0) || "+-.".unicodeScalars.contains($0) })
                else { return nil }
                return scheme.lowercased()
            }
            if "\\/#?".unicodeScalars.contains(scalars[index]) { break }
        }
        return "_relative"
    }
}

private extension Unicode.Scalar {
    var isASCIILetter: Bool { ("a"..."z").contains(self) || ("A"..."Z").contains(self) }
}
