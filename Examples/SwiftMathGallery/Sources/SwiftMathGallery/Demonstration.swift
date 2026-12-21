import Foundation

/// A formula that shows what an invisible command does.
///
/// Forty of the catalogue's examples are valid commands that draw no ink of
/// their own, such as `\quad`, `\vphantom{(}` or `\def\hail{Hi!}`: drawn
/// alone, their box is empty. Their card keeps the documented source and
/// adds one of these, labelled as a demonstration: the command in a small
/// formula, the same formula without it (the control) and a sentence on
/// what to look for. The catalogue (`SwiftMathReference`) stays the only
/// list of commands; this table only adds a demonstration to an example
/// that it names by ``GalleryExample/id``.
struct Demonstration: Hashable, Sendable {
    /// What kind of command the example documents.
    enum Kind: String, Hashable, Sendable {
        case space, strut, lineControl, environment, definition, comment, noOp, size
    }

    /// The command as the reader knows it, such as `\quad`.
    let command: String
    let kind: Kind
    /// The demonstration's TeX source, which uses the command.
    let source: String
    /// Whether it is drawn in display style.
    let display: Bool
    /// The same formula without the command, or for a definition what it
    /// expands to.
    let control: String
    /// What the demonstration shows, in a sentence or two.
    let explanation: String
    /// True when the command changes nothing that a single drawing can show,
    /// such as where a line may break: the explanation carries the point.
    let looksLikeControl: Bool

    /// The demonstration's label.
    var title: String {
        switch kind {
        case .definition: "Defined, then used"
        case .comment: "With the comment"
        default: "With \(command)"
        }
    }

    /// The control's label.
    var controlTitle: String {
        switch kind {
        case .definition: "Written out"
        case .comment: "Without it"
        default: "Without \(command)"
        }
    }
}

extension Demonstration {
    /// The demonstration of a catalogue example, if it has one.
    static func of(_ example: GalleryExample) -> Demonstration? { byExample[example.id] }

    /// The demonstrations, keyed by ``GalleryExample/id``. These are the
    /// examples that draw an empty box at the gallery's padding of zero in
    /// every font (issue #27); the gallery's tests check that each one draws
    /// and that every other example draws by itself.
    static let byExample: [String: Demonstration] = {
        var table: [String: Demonstration] = [:]
        func add(_ id: String, _ command: String, _ kind: Kind, _ source: String, display: Bool = false,
                 control: String, looksLikeControl: Bool = false, _ explanation: String) {
            precondition(table[id] == nil, "Two demonstrations for \(id)")
            table[id] = Demonstration(command: command, kind: kind, source: source, display: display,
                                      control: control, explanation: explanation, looksLikeControl: looksLikeControl)
        }
        /// A space or strut between a and b, beside a b.
        func between(_ id: String, _ command: String, _ explanation: String, kind: Kind = .space) {
            add(id, command, kind, "a\(command) b", control: "a b", explanation)
        }

        // Environment settings and line controls.
        add("functions/2/0/12", #"\arraystretch"#, .environment,
            #"\def\arraystretch{1.5}\begin{matrix}a&b\\c&d\end{matrix}"#, display: true,
            control: #"\begin{matrix}a&b\\c&d\end{matrix}"#,
            "Setting \\arraystretch to 1.5 spreads the rows of the matrix that follows by half again. The setting itself draws nothing.")
        add("functions/2/0/39", #"\nonumber"#, .environment,
            #"\begin{align}a&=b\nonumber\\c&=d\end{align}"#, display: true,
            control: #"\begin{align}a&=b\\c&=d\end{align}"#,
            "align numbers each row. \\nonumber drops the number of the row it ends: only the second row keeps one.")
        add("functions/2/0/40", #"\notag"#, .environment,
            #"\begin{align}a&=b\notag\\c&=d\end{align}"#, display: true,
            control: #"\begin{align}a&=b\\c&=d\end{align}"#,
            "align numbers each row. \\notag, like \\nonumber, drops the number of the row it ends: only the second row keeps one.")
        add("functions/2/0/41", #"\\"#, .lineControl,
            #"\begin{matrix}a\\b\end{matrix}"#, display: true,
            control: #"\begin{matrix}a b\end{matrix}"#,
            "\\\\ ends a row of an environment, so b moves to a row of its own.")
        add("functions/5/1/0", #"\nobreak"#, .lineControl, #"a\nobreak b"#, control: "a b", looksLikeControl: true,
            "\\nobreak forbids a line break at its place when a formula in running text wraps. A formula drawn on its own never wraps, so it looks exactly like the one without it.")
        add("functions/5/1/2", #"\allowbreak"#, .lineControl, #"a\allowbreak b"#, control: "a b", looksLikeControl: true,
            "\\allowbreak allows a line break at its place when a formula in running text wraps. A formula drawn on its own never wraps, so it looks exactly like the one without it.")
        add("functions/5/1/3", #"\newline"#, .lineControl, #"a\newline b"#, control: "a b",
            "\\newline starts a new line: b moves below a.")

        // Spaces: width without ink, so they show only between two letters.
        between("functions/5/3/6", #"\,"#, "A thin space: 3 mu, a sixth of an em.")
        between("functions/5/3/7", #"\thinspace"#, "A thin space, the same as \\, : 3 mu, a sixth of an em.")
        between("functions/5/3/8", #"\>"#, "A medium space: 4 mu, two ninths of an em.")
        between("functions/5/3/9", #"\:"#, "A medium space, the same as \\> : 4 mu, two ninths of an em.")
        between("functions/5/3/10", #"\medspace"#, "A medium space, the same as \\> : 4 mu, two ninths of an em.")
        between("functions/5/3/11", #"\;"#, "A thick space: 5 mu, five eighteenths of an em.")
        between("functions/5/3/12", #"\thickspace"#, "A thick space, the same as \\; : 5 mu, five eighteenths of an em.")
        between("functions/5/3/14", #"\enspace"#, "A space of half an em.")
        between("functions/5/3/15", #"\hphantom{content}"#,
                "\\hphantom takes the width of its argument without drawing it, and no height: here the width of “content”.", kind: .strut)
        between("functions/5/3/16", #"\quad"#, "A space of one em, the width of the font's size.")
        add("functions/5/3/17", #"\vphantom{content}"#, .strut, #"a\vphantom{\int} b"#, control: "a b",
            "\\vphantom takes the height and depth of its argument without drawing it, and no width: the formula's box grows, the letters stay put. No letter of “content” is taller than b, so this demonstration uses \\int, which is.")
        between("functions/5/3/18", #"\qquad"#, "A space of two em.")
        between("functions/5/3/19", #"\!"#, "A negative thin space: −3 mu. It pulls b towards a.")
        between("functions/5/3/20", #"\negthinspace"#, "A negative thin space, the same as \\! : −3 mu. It pulls b towards a.")
        between("functions/5/3/21", #"\negmedspace"#, "A negative medium space: −4 mu. It pulls b towards a.")
        between("functions/5/3/22", #"\nobreakspace"#, "A space as wide as a space in text, where a line in running text may not break.")
        between("functions/5/3/23", #"\negthickspace"#, "A negative thick space: −5 mu. It pulls b towards a.")
        between("functions/5/3/24", #"\space"#, "A space as wide as a space in text.")
        between("functions/5/3/25", #"\mathstrut"#,
                "\\mathstrut is an invisible strut as tall and deep as a parenthesis: the formula's box grows to that height, the letters stay put.", kind: .strut)
        between("functions/5/3/26", #"\vphantom{(}"#,
                "\\vphantom{(} takes the height and depth of a parenthesis without drawing it: the formula's box grows to that height, the letters stay put.", kind: .strut)
        between("functions/5/3/27", #"\kern1em"#, "A kern of one em: space of exactly the width given.")
        between("table/17/0/11", #"\space"#, "A space as wide as a space in text.")

        // Definitions: a definition draws nothing; using it draws its expansion.
        add("functions/6/0/0", #"\gdef"#, .definition, #"\gdef\VERT{|}\VERT x\VERT"#, control: "|x|",
            "\\gdef defines \\VERT as a vertical bar for every later formula; using it twice draws the same as writing the bars out.")
        add("functions/7/0/2", #"\edef"#, .definition, #"\edef\pair#1#2{#1+#2}\pair{a}{b}"#, control: "a+b",
            "\\edef defines \\pair with two arguments, expanding its definition at once; \\pair{a}{b} then draws a+b.")
        add("functions/7/0/3", #"\xdef"#, .definition, #"\xdef\pair#1#2{#1+#2}\pair{a}{b}"#, control: "a+b",
            "\\xdef is a global \\edef: it defines \\pair for every later formula; \\pair{a}{b} draws a+b.")
        add("functions/7/0/4", #"\let"#, .definition, #"\let\foo=\bar\foo{x}"#, control: #"\bar{x}"#,
            "\\let makes \\foo another name for \\bar, so \\foo{x} draws a bar over x.")
        add("functions/7/0/6", #"\global\def"#, .definition, #"\global\def\pair#1#2{#1+#2}\pair{a}{b}"#, control: "a+b",
            "\\global\\def defines \\pair for every later formula; \\pair{a}{b} draws a+b.")
        add("functions/7/0/7", #"\relax"#, .noOp, #"a\relax+b"#, control: "a+b", looksLikeControl: true,
            "\\relax does nothing. It ends what a command is reading, such as the unit of a \\kern, without adding anything, so a formula with it looks like the one without it.")
        add("functions/7/0/8", #"\expandafter"#, .definition, #"\def\A{x}\expandafter\bar\A"#, control: #"\bar{x}"#,
            "\\expandafter expands \\A into x before \\bar reads its argument, so the bar goes over x.")
        add("functions/7/0/9", #"\noexpand"#, .definition, #"\def\A{x}\edef\B{\noexpand\A}\def\A{y}\B"#, control: "y",
            "\\noexpand keeps \\A unexpanded inside \\edef, so \\B uses \\A's later definition and draws y, not x.")
        add("table/16/0/12", #"\def"#, .definition, #"\def\hail{Hi!}\hail"#, control: "Hi!",
            "\\def defines \\hail; using it draws its definition.")

        // A comment, and a size switch.
        add("table/0/0/3", "%", .comment, "a+b %this is a comment", control: "a+b",
            "Everything from % to the end of the line is a comment and is not drawn.")
        add("table/18/0/42", #"\tiny"#, .size, #"A{\tiny A}"#, control: "AA",
            "\\tiny makes what follows it in its group the smallest size; by itself there is nothing to make smaller.")
        return table
    }()
}
