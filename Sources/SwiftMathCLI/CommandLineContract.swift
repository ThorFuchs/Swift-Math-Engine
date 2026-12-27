// The command line as data: parsing, help, `capabilities` and the shell
// completions all read it, so they cannot disagree. Adapted from
// Swift-Markdown-Engine's CommandLineContract.swift.
import Foundation

/// What a run ended with. From 1.0 on a status changes its meaning only with a new major version.
enum ExitStatus: Int32, CaseIterable, Sendable {
    case success = 0
    /// The call or the formula is wrong, or the input cannot be read.
    case invalid = 2
    case unsupported = 3
    case limit = 4
    case failure = 70

    var meaning: String {
        switch self {
        case .success: "success"
        case .invalid: "usage error, unreadable input or invalid formula"
        case .unsupported: "formula the engine does not support"
        case .limit: "input or budget limit"
        case .failure: "drawing or output failure"
        }
    }
}

/// One option of a command.
struct OptionSpecification: Sendable {
    let name: String
    /// Another spelling, such as `-o`.
    let aliases: [String]
    /// Name of the value in the help, nil for a flag.
    let value: String?
    /// The accepted values, empty when any is.
    let choices: [String]
    /// Whether the option may be given more than once with different values.
    let repeats: Bool
    let summary: String

    init(
        _ name: String, aliases: [String] = [], value: String? = nil, choices: [String] = [], repeats: Bool = false,
        _ summary: String
    ) {
        self.name = name
        self.aliases = aliases
        self.value = value
        self.choices = choices
        self.repeats = repeats
        self.summary = summary
    }
}

/// One command.
struct CommandSpecification: Sendable {
    let name: String
    let summary: String
    /// Name of the operand, such as `file`.
    let operand: String?
    /// Whether the command works without its operand.
    let operandIsOptional: Bool
    /// The accepted values of the operand, empty when any is.
    let operandChoices: [String]
    let options: [OptionSpecification]
    let discussion: String

    init(
        _ name: String, _ summary: String, operand: String? = nil, operandIsOptional: Bool = false, operandChoices: [String] = [],
        options: [OptionSpecification] = [], discussion: String = ""
    ) {
        self.name = name
        self.summary = summary
        self.operand = operand
        self.operandIsOptional = operandIsOptional
        self.operandChoices = operandChoices
        self.options = options
        self.discussion = discussion
    }
}

/// A call that does not match the specification.
struct UsageError: Error, Sendable, Equatable, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// A call that does.
struct Invocation: Sendable, Equatable {
    let command: String
    let operand: String?
    /// Values by option name, in the order given; a flag has an empty value.
    let options: [String: [String]]

    func value(_ option: String) -> String? { options[option]?.last }
    func values(_ option: String) -> [String] { options[option] ?? [] }
    func has(_ option: String) -> Bool { options[option] != nil }
}

/// The whole command line as data: parsing, help, `capabilities` and shell
/// completions all read it, so they cannot disagree.
struct CommandLineContract: Sendable {
    let name: String
    let aliases: [String]
    let version: String
    let summary: String
    let commands: [CommandSpecification]

    init(name: String, aliases: [String], version: String, summary: String, commands: [CommandSpecification]) {
        self.name = name
        self.aliases = aliases
        self.version = version
        self.summary = summary
        self.commands = commands
    }

    func command(_ name: String) -> CommandSpecification? { commands.first { $0.name == name } }

    /// Reads a call. `--` ends the options; a lone `-` is an operand. `--help` ends the reading.
    func parse(_ arguments: [String]) throws(UsageError) -> Invocation {
        guard let first = arguments.first else { throw UsageError("no command") }
        guard let command = command(first) else { throw UsageError("unknown command: \(first)") }
        var operand: String?
        var options: [String: [String]] = [:]
        var rest = arguments.dropFirst()
        var optionsEnded = false
        while let argument = rest.popFirst() {
            if argument == "--", !optionsEnded {
                optionsEnded = true
                continue
            }
            if optionsEnded || argument == "-" || !argument.hasPrefix("-") {
                guard command.operand != nil else { throw UsageError("\(command.name) takes no \(argument)") }
                guard operand == nil else { throw UsageError("\(command.name) takes one <\(command.operand ?? "")>, not also \(argument)") }
                operand = argument
                continue
            }
            var name = argument
            var attached: String?
            if argument.hasPrefix("--"), let equals = argument.firstIndex(of: "=") {
                name = String(argument[..<equals])
                attached = String(argument[argument.index(after: equals)...])
            }
            guard let option = command.options.first(where: { $0.name == name || $0.aliases.contains(name) }) else {
                throw UsageError(commands.contains { $0.options.contains { $0.name == name || $0.aliases.contains(name) } }
                    ? "\(command.name) does not take \(name)" : "unknown option: \(name)")
            }
            guard let valueName = option.value else {
                guard attached == nil else { throw UsageError("\(option.name) takes no value") }
                options[option.name] = [""]
                if option.name == "--help" { return Invocation(command: command.name, operand: nil, options: options) }
                continue
            }
            guard let value = attached ?? rest.popFirst() else { throw UsageError("\(option.name) needs <\(valueName)>") }
            guard option.repeats || options[option.name] == nil else { throw UsageError("duplicate \(option.name)") }
            guard option.choices.isEmpty || option.choices.contains(value) else {
                throw UsageError("\(option.name) takes \(option.choices.joined(separator: ", ")), not \(value)")
            }
            options[option.name, default: []].append(value)
        }
        if let name = command.operand {
            guard operand != nil || command.operandIsOptional else { throw UsageError("\(command.name) needs <\(name)>") }
            if let operand, !command.operandChoices.isEmpty, !command.operandChoices.contains(operand) {
                throw UsageError("\(command.name) takes \(command.operandChoices.joined(separator: ", ")), not \(operand)")
            }
        }
        return Invocation(command: command.name, operand: operand, options: options)
    }

    // MARK: Help

    var help: String {
        let width = commands.map(\.name.count).max() ?? 0
        return """
            \(name) \(version): \(summary)

            usage: \(name) <command> [options]

            \(commands.map { "  \(padded($0.name, width))  \($0.summary)" }.joined(separator: "\n"))

            \(name) help <command> shows the options of a command.

            Exit status: \(ExitStatus.allCases.map { "\($0.rawValue) \($0.meaning)" }.joined(separator: ", ")).

            """
    }

    func help(for command: CommandSpecification) -> String {
        var usage = "usage: \(name) \(command.name)"
        if let operand = command.operand { usage += command.operandIsOptional ? " [<\(operand)>]" : " <\(operand)>" }
        if !command.options.isEmpty { usage += " [options]" }
        var text = "\(command.summary)\n\n\(usage)\n"
        if !command.options.isEmpty {
            let spellings = command.options.map { option in
                ([option.name] + option.aliases).joined(separator: ", ") + (option.value.map { " <\($0)>" } ?? "")
            }
            let width = spellings.map(\.count).max() ?? 0
            text += "\n"
            for (spelling, option) in zip(spellings, command.options) {
                text += "  \(padded(spelling, width))  \(option.summary)\n"
                if !option.choices.isEmpty {
                    text += "  \(padded("", width))  \(option.choices.joined(separator: ", "))\n"
                }
            }
        }
        if !command.discussion.isEmpty { text += "\n\(command.discussion)\n" }
        return text
    }

    private func padded(_ text: String, _ width: Int) -> String {
        text + String(repeating: " ", count: max(0, width - text.count))
    }

    // MARK: Machine-readable description

    /// Has the shape of `jnc capabilities --json`. Version 1 only gains
    /// members; renaming or removing one needs a new version.
    private struct Capabilities: Encodable {
        struct Executable: Encodable {
            let name: String
            let aliases: [String]
            let version: String
        }
        struct Option: Encodable {
            let name: String
            let aliases: [String]
            let value: String?
            let choices: [String]
            let repeats: Bool
            let summary: String
        }
        struct Command: Encodable {
            let name: String
            let summary: String
            let operands: [String]
            let operandsAreOptional: Bool
            let operandChoices: [String]
            let options: [Option]
        }
        struct Status: Encodable {
            let status: Int32
            let meaning: String
        }
        let version = 1
        let executable: Executable
        let commands: [Command]
        let exitStatuses: [Status]
    }

    func capabilities() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let value = Capabilities(
            executable: .init(name: name, aliases: aliases, version: version),
            commands: commands.map { command in
                .init(
                    name: command.name, summary: command.summary, operands: command.operand.map { [$0] } ?? [],
                    operandsAreOptional: command.operandIsOptional, operandChoices: command.operandChoices,
                    options: command.options.map {
                        .init(
                            name: $0.name, aliases: $0.aliases, value: $0.value, choices: $0.choices, repeats: $0.repeats,
                            summary: $0.summary)
                    })
            },
            exitStatuses: ExitStatus.allCases.map { .init(status: $0.rawValue, meaning: $0.meaning) })
        return String(decoding: try encoder.encode(value), as: UTF8.self) + "\n"
    }

    // MARK: Completions

    static let shells = ["bash", "zsh", "fish"]

    func completions(for shell: String) -> String? {
        switch shell {
        case "bash": bashCompletions
        case "zsh": zshCompletions
        case "fish": fishCompletions
        default: nil
        }
    }

    private var programs: [String] { [name] + aliases }

    private var bashCompletions: String {
        let function = "_" + name.replacingOccurrences(of: "-", with: "_")
        var cases = ""
        for command in commands {
            let words = (command.options.flatMap { [$0.name] + $0.aliases } + command.operandChoices).joined(separator: " ")
            cases += "    \(command.name)) words=\"\(words)\" ;;\n"
        }
        var values = ""
        for option in uniqueOptions where !option.choices.isEmpty {
            let spellings = ([option.name] + option.aliases).joined(separator: "|")
            values += "    \(spellings)) COMPREPLY=($(compgen -W \"\(option.choices.joined(separator: " "))\" -- \"$current\")); return ;;\n"
        }
        return """
            \(function)() {
              local current="${COMP_WORDS[COMP_CWORD]}" previous="${COMP_WORDS[COMP_CWORD-1]}" words=""
              if [ "$COMP_CWORD" -eq 1 ]; then
                COMPREPLY=($(compgen -W "\(commands.map(\.name).joined(separator: " ")) --help --version" -- "$current"))
                return
              fi
              case "$previous" in
            \(values)  esac
              case "${COMP_WORDS[1]}" in
            \(cases)  esac
              COMPREPLY=($(compgen -W "$words" -- "$current") $(compgen -f -- "$current"))
            }
            complete -o filenames -F \(function) \(programs.joined(separator: " "))

            """
    }

    /// Every option once, by name; the same name means the same everywhere.
    private var uniqueOptions: [OptionSpecification] {
        var seen = Set<String>()
        return commands.flatMap(\.options).filter { seen.insert($0.name).inserted }
    }

    private var zshCompletions: String {
        func quoted(_ text: String) -> String {
            text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "'\\''")
                .replacingOccurrences(of: ":", with: "\\:")
                .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        }
        let function = "_" + name.replacingOccurrences(of: "-", with: "_")
        var cases = ""
        for command in commands {
            var lines: [String] = []
            for option in command.options {
                let value = option.value.map { value in
                    ":\(value):" + (option.choices.isEmpty ? "_files" : "(\(option.choices.joined(separator: " ")))")
                } ?? ""
                let repeats = option.repeats ? "*" : ""
                for spelling in [option.name] + option.aliases {
                    lines.append("'\(repeats)\(spelling)[\(quoted(option.summary))]\(value)'")
                }
            }
            if let operand = command.operand {
                let source = command.operandChoices.isEmpty ? "_files" : "(\(command.operandChoices.joined(separator: " ")))"
                lines.append("'\(command.operandIsOptional ? "::" : ":")\(operand):\(source)'")
            }
            cases += "    \(command.name)) _arguments \(lines.joined(separator: " ")) ;;\n"
        }
        return """
            #compdef \(programs.joined(separator: " "))
            \(function)() {
              if (( CURRENT == 2 )); then
                local -a commands
                commands=(\(commands.map { "'\($0.name):\(quoted($0.summary))'" }.joined(separator: " ")))
                _describe command commands
                return
              fi
              local command="$words[2]"
              shift words
              (( CURRENT-- ))
              case "$command" in
            \(cases)  esac
            }
            # Installed as a file of $fpath this runs as the completion itself; sourced it registers one.
            case "${funcstack[1]}" in
              \(programs.map { "_" + $0 }.joined(separator: "|"))) \(function) "$@" ;;
              *) compdef \(function) \(programs.joined(separator: " ")) ;;
            esac

            """
    }

    private var fishCompletions: String {
        func quoted(_ text: String) -> String {
            "'" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'") + "'"
        }
        var lines: [String] = []
        for program in programs {
            for command in commands {
                lines.append("complete -c \(program) -n __fish_use_subcommand -a \(command.name) -d \(quoted(command.summary))")
                let condition = "-n '__fish_seen_subcommand_from \(command.name)'"
                for option in command.options {
                    var line = "complete -c \(program) \(condition) -l \(option.name.dropFirst(2))"
                    for alias in option.aliases {
                        line += alias.hasPrefix("--") ? " -l \(alias.dropFirst(2))" : " -s \(alias.dropFirst())"
                    }
                    if option.value != nil { line += " -r" }
                    if !option.choices.isEmpty { line += " -f -a \(quoted(option.choices.joined(separator: " ")))" }
                    lines.append(line + " -d \(quoted(option.summary))")
                }
                if !command.operandChoices.isEmpty {
                    lines.append("complete -c \(program) \(condition) -f -a \(quoted(command.operandChoices.joined(separator: " ")))")
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
