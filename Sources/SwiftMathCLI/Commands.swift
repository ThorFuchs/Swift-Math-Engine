// The commands and options of swift-math.

private let help = OptionSpecification("--help", aliases: ["-h"], "Show the options of the command.")
private let messages = OptionSpecification(
    "--diagnostics", value: "format", choices: ["human", "json"],
    "Messages on standard error: text or one JSON object per line. Default: human.")
private let parsing = [
    OptionSpecification("--display", "Display style instead of inline."),
    OptionSpecification("--macro", value: "name=body", repeats: true,
                        #"A macro, as KaTeX's macros option, such as '\RR=\mathbb{R}'. May be repeated."#),
    OptionSpecification("--no-throw", "Draw a formula that does not parse as its source text instead of failing."),
    OptionSpecification("--error-color", value: "color", "Error colour, #rgb or #rrggbb. Default: #cc0000."),
    OptionSpecification("--trust", #"Let \href, \url and the \html commands take effect."#),
    OptionSpecification("--color-is-text-color", #"\color takes an argument, as \textcolor does."#),
    OptionSpecification("--max-size", value: "ems", "Cap every size written in the source."),
    OptionSpecification("--min-rule-thickness", value: "ems", "Least thickness of bars, lines and borders."),
    OptionSpecification("--max-expand", value: "n", "At most n macro expansions, or Infinity. Default: 1000."),
    OptionSpecification("--leqno", "Equation numbers and tags on the left."),
    OptionSpecification("--fleqn", "A tagged display formula flush left."),
]
/// The options that only SVG, PNG and PDF take.
let drawingOptions = [
    OptionSpecification("--font", value: "name", choices: ["katex", "stix", "plex"], "SVG, PNG, PDF: the fonts. Default: stix."),
    OptionSpecification("--size", value: "points", "SVG, PNG, PDF: nominal size, 1 to 512. Default: 20."),
    OptionSpecification("--padding", value: "points", "SVG, PNG, PDF: space around the formula. Default: 2."),
    OptionSpecification("--scale", value: "n", "PNG: pixels per point, up to 8. Default: 2."),
    OptionSpecification("--color", value: "color", "SVG, PNG, PDF: foreground, #rgb, #rrggbb or #rrggbbaa. Default: #000000."),
    OptionSpecification("--background", value: "color", "SVG, PNG: background. Default: transparent."),
    OptionSpecification("--no-system-fonts", "SVG, PNG, PDF: fail on text characters the font lacks instead of using an installed font."),
]
let outputFormats = ["mathml", "typst", "omml", "odf", "svg", "png", "pdf"]

let contract = CommandLineContract(
    name: "swift-math", aliases: ["mtc"], version: swiftMathVersion,
    summary: "checks KaTeX formulas and renders them",
    commands: [
        CommandSpecification(
            "check", "Report every problem of a formula and write nothing else.", operand: "file", operandIsOptional: true,
            options: parsing + [messages, help],
            discussion: "Reads standard input without a file or with -."),
        CommandSpecification(
            "render", "Render a formula as MathML, Typst, OMML, ODF, SVG, PNG or PDF.", operand: "file", operandIsOptional: true,
            options: [
                OptionSpecification("--format", value: "format", choices: outputFormats, "Output format. Required."),
                OptionSpecification("--output", aliases: ["-o"], value: "path", "Write here instead of standard output."),
            ] + parsing + [
                OptionSpecification("--strict", "Typst, OMML, ODF: fail when the formula has no exact form."),
                OptionSpecification("--links", #"Typst: write \href and \url as Typst links."#),
                OptionSpecification("--provenance", "MathML: keep the source span of every element."),
                OptionSpecification("--stylesheet", value: "path", "MathML: save the stylesheet that goes with it."),
            ] + drawingOptions + [messages, help],
            discussion: "Reads standard input without a file or with -."),
        CommandSpecification(
            "capabilities", "Describe commands, options and exit statuses; reads no input.",
            options: [OptionSpecification("--json", "As JSON, which is the only format."), help]),
        CommandSpecification(
            "completions", "Write the completions for a shell.", operand: "shell",
            operandChoices: CommandLineContract.shells, options: [help]),
        CommandSpecification(
            "version", "Print the version, as --version does.",
            options: [OptionSpecification("--json", "As JSON."), help]),
    ])
