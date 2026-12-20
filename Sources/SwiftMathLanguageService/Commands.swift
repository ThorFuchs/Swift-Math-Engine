import Foundation

extension MathLanguageService {
    /// A control sequence that KaTeX 0.19.1 knows, from its own tables and its
    /// documentation.
    public struct Command: Hashable, Sendable {
        /// What a command is in KaTeX.
        public enum Kind: String, Hashable, Sendable {
            /// A symbol, such as `\alpha` or `\leq`.
            case symbol
            /// A function with arguments or a special parser, such as `\frac`.
            case function
            /// A macro that expands to other TeX, such as `\iff`.
            case macro
            /// A command that KaTeX's support table lists as not supported.
            case unsupported
        }

        /// The command with its backslash, such as `\frac`.
        public let name: String
        /// What the command is.
        public let kind: Kind
        /// The modes it can be used in: `math`, `text` or both. Empty for an
        /// unsupported command.
        public let modes: [String]
        /// The number of required arguments, when KaTeX declares one.
        public let arguments: Int?
        /// The number of optional arguments in brackets, such as the index of `\sqrt`.
        public let optionalArguments: Int
        /// KaTeX's type of each argument, optional ones first, such as `text`,
        /// `color`, `size` or `url`; empty when every argument is ordinary math.
        public let argumentTypes: [String]
        /// The character a symbol stands for, such as `≤` for `\leq`.
        public let character: String?
        /// KaTeX's class of a math symbol: `rel`, `bin`, `op-token`, `open`,
        /// `close`, `punct`, `inner`, `mathord`, `textord`, `accent-token` or `spacing`.
        public let symbolClass: String?
        /// The section of KaTeX's Supported Functions page that lists it.
        public let section: String?
        /// The documentation's example, or nil when it has none.
        public let example: String?
        /// The documentation's note, such as an alternative for an unsupported command.
        public let note: String?
        /// How often the documentation's examples use it; completion ranks by it.
        public let uses: Int
        /// The replacement text of a macro from the render options' `macros`,
        /// such as `\mathbb{R}` for `\RR`; nil for KaTeX's own commands.
        public let expansion: String?

        /// Whether the command can be used in math mode.
        public var isMath: Bool { modes.contains("math") }
        /// Whether the command can be used in text mode, such as inside `\text{…}`.
        public var isText: Bool { modes.contains("text") }

        /// How the command is written with its arguments, such as `\frac{#1}{#2}`
        /// or `\sqrt[#1]{#2}`, and the range of each argument in that label,
        /// optional ones first. Offsets count UTF-16 code units.
        public var signature: (label: String, parameters: [Range<Int>]) {
            var label = name
            var parameters: [Range<Int>] = []
            var index = 1
            func add(_ open: String, _ close: String) {
                label += open
                let start = label.utf16.count
                label += "#\(index)"
                parameters.append(start..<label.utf16.count)
                label += close
                index += 1
            }
            for _ in 0..<optionalArguments { add("[", "]") }
            for _ in 0..<(arguments ?? 0) { add("{", "}") }
            return (label, parameters)
        }

        init(_ record: CommandTable.CommandRecord) {
            name = record.name
            kind = Kind(rawValue: record.kind) ?? .macro
            modes = record.modes ?? []
            arguments = record.arguments
            optionalArguments = record.optionalArguments ?? 0
            argumentTypes = record.argumentTypes ?? []
            character = record.character
            symbolClass = record.class
            section = record.section
            example = record.example
            note = record.note
            uses = record.uses ?? 0
            expansion = nil
        }

        /// A macro from the render options: usable in math and text, with as
        /// many arguments as the highest `#1` to `#9` its replacement text uses.
        init(macro name: String, expansion: String) {
            self.name = name
            kind = .macro
            modes = ["math", "text"]
            var highest = 0
            let scalars = Array(expansion.unicodeScalars)
            for (index, scalar) in scalars.enumerated() where scalar == "#" && index + 1 < scalars.count {
                if let digit = Int(String(scalars[index + 1])), (1...9).contains(digit) { highest = max(highest, digit) }
            }
            arguments = highest
            optionalArguments = 0
            argumentTypes = []
            character = nil
            symbolClass = nil
            section = nil
            example = nil
            note = nil
            uses = 0
            self.expansion = expansion
        }

        /// A Markdown description, as hover shows it: the signature, the
        /// section, the documentation's example and note, or a macro's
        /// replacement text.
        public var markdown: String { MathLanguageService.markdown(self) }

        /// The type of argument `index`, counting optional arguments first.
        func argumentType(_ index: Int) -> String? {
            index < argumentTypes.count ? argumentTypes[index] : nil
        }
    }

    /// An environment that KaTeX 0.19.1 knows, such as `matrix` or `aligned`.
    public struct Environment: Hashable, Sendable {
        /// The name between the braces of `\begin{…}`.
        public let name: String
        /// The number of arguments after `\begin{name}`, such as the column
        /// specification of `array`.
        public let arguments: Int
        /// The section of KaTeX's Supported Functions page that lists it.
        public let section: String?
        /// How often the documentation's examples use it.
        public let uses: Int

        init(_ record: CommandTable.EnvironmentRecord) {
            name = record.name
            arguments = record.arguments ?? 0
            section = record.section
            uses = record.uses ?? 0
        }
    }
}

/// The command table, built by Tools/LanguageService/make_commands.cjs.
struct CommandTable: Sendable {
    let commands: [MathLanguageService.Command]
    let environments: [MathLanguageService.Environment]
    let byName: [String: MathLanguageService.Command]
    let environmentsByName: [String: MathLanguageService.Environment]

    struct CommandRecord: Decodable {
        let name: String
        let kind: String
        let modes: [String]?
        let arguments: Int?
        let optionalArguments: Int?
        let argumentTypes: [String]?
        let character: String?
        let `class`: String?
        let section: String?
        let example: String?
        let note: String?
        let uses: Int?
    }

    struct EnvironmentRecord: Decodable {
        let name: String
        let arguments: Int?
        let section: String?
        let uses: Int?
    }

    private struct File: Decodable {
        let commands: [CommandRecord]
        let environments: [EnvironmentRecord]
    }

    static let shared: CommandTable = {
        guard let url = Bundle.module.url(forResource: "katex-commands", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            return CommandTable(commands: [], environments: [])
        }
        return CommandTable(commands: file.commands.map(MathLanguageService.Command.init),
                            environments: file.environments.map(MathLanguageService.Environment.init))
    }()

    /// The table with macros from the render options, which take the place
    /// of KaTeX commands of the same name, as they do when rendering.
    func adding(macros: [String: String]) -> CommandTable {
        let user = macros.filter { $0.key.hasPrefix("\\") && $0.key.count > 1 }
            .sorted { $0.key < $1.key }
            .map { MathLanguageService.Command(macro: $0.key, expansion: $0.value) }
        guard !user.isEmpty else { return self }
        let names = Set(user.map(\.name))
        return CommandTable(commands: user + commands.filter { !names.contains($0.name) }, environments: environments)
    }

    init(commands: [MathLanguageService.Command], environments: [MathLanguageService.Environment]) {
        self.commands = commands
        self.environments = environments
        byName = Dictionary(commands.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        environmentsByName = Dictionary(environments.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
