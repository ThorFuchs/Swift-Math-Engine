# The `swift-math` command

`swift-math` checks KaTeX formulas and renders them as MathML, Typst, OMML, ODF, SVG, PNG or PDF from the command line. It is the package's executable product and builds on macOS and Linux.

```bash
swift run swift-math version
swift build -c release --product swift-math   # .build/release/swift-math
```

A Homebrew package can install it as `mtc` as well; both names run the same program. [CLI-PROGRAMS.md](CLI-PROGRAMS.md) describes the finished programs.

## Commands

```text
swift-math check [FILE|-] [KaTeX options]
swift-math render [FILE|-] --format mathml|typst|omml|odf|svg|png|pdf [options]
swift-math capabilities [--json]
swift-math completions bash|zsh|fish
swift-math version | --version [--json]
swift-math help [COMMAND] | --help
```

`check` and `render` read one formula, without math delimiters such as `$`, from `FILE` or from standard input (`-` or no file). One trailing line end, `\n` or `\r\n`, is not part of the formula, so `echo` works. The input is UTF-8 and at most 64 KiB.

### check

Parses the formula as the renderer does and reports every problem on standard error, with its code and its span in UTF-8 bytes. It writes nothing on success.

```bash
$ echo '\frac{a}{b' | swift-math check
error: invalidSyntax at 8..<9: Unterminated math argument; expected }
```

`check` parses the formula as `render` does, so it takes KaTeX's render options (the first table below), such as `--macro`, `--trust` or `--max-expand`, but none of the options that choose an output. Its exit status says what kind of problem the formula has (see below).

### render

Renders the formula in the format given by `--format` and writes it to standard output, or to the file given by `-o`. Warnings, such as a Typst approximation, go to standard error.

```bash
echo '\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}' | swift-math render --format png --display -o gauss.png
echo 'x^2 + \frac{1}{\sqrt{x}}' | swift-math render --format typst --display     # $ x^(2)\+frac(1, sqrt(x)) $
echo 'E = mc^2' | swift-math render --format mathml --stylesheet math.css > formula.mathml
echo '\frac{a}{b}' | swift-math render --format omml --display                    # <m:oMathPara><m:oMath><m:f>…
echo '\frac{a}{b}' | swift-math render --format odf                               # <math xmlns=…><semantics><mfrac>…
```

### capabilities

Describes the commands, their options and the exit statuses as JSON, for scripts and other tools. It reads no input. `version` in the result is the version of the description, now 1; it only gains members.

### completions

Writes the completions for a shell. They complete `swift-math` and `mtc`.

```bash
eval "$(swift-math completions bash)"      # in ~/.bashrc
eval "$(swift-math completions zsh)"       # in ~/.zshrc, after compinit
swift-math completions fish | source       # in ~/.config/fish/config.fish
```

### version

Prints the version and the KaTeX version whose input it reads, such as `swift-math 1.4.0 (KaTeX 0.19.1 input)`; with `--json` as an object with `name`, `version` and `katexVersion`.

## Options

KaTeX's render options, for every format:

| Option | Meaning |
| --- | --- |
| `--display` | Display style instead of inline. |
| `--macro NAME=BODY` | A macro, as KaTeX's `macros` option, such as `'\RR=\mathbb{R}'`. May be repeated. |
| `--no-throw` | Draw a formula that does not parse as its source text in the error colour instead of failing (KaTeX's `throwOnError: false`). |
| `--error-color COLOR` | The error colour, `#rgb` or `#rrggbb` (the `#` may be left out); `#cc0000` by default. |
| `--trust` | Let `\href`, `\url` and the `\html…` commands take effect (KaTeX's `trust: true`). |
| `--color-is-text-color` | `\color` takes an argument, as `\textcolor` does. |
| `--max-size EMS` | Cap every size written in the source at this many ems. |
| `--min-rule-thickness EMS` | The least thickness of bars, lines and borders, in ems. |
| `--max-expand N` | At most N macro expansions (1000 by default), or `Infinity` for no limit beyond the engine's budgets. |
| `--leqno` | Equation numbers and tags on the left. |
| `--fleqn` | A tagged displayed formula flush left. |

For MathML:

| Option | Meaning |
| --- | --- |
| `--provenance` | Keep the source span and node id of every element. |
| `--stylesheet PATH` | Also write the CSS that the markup needs. |

For Typst:

| Option | Meaning |
| --- | --- |
| `--strict` | Fail, with status 3, when the formula has no exact Typst form, instead of approximating. |
| `--links` | Write `\href` and `\url` as Typst links. They must also be trusted, with `--trust`. |

For OMML, which writes the `m:oMath` element inline and `m:oMathPara` with `--display`, without namespace declarations:

| Option | Meaning |
| --- | --- |
| `--strict` | Fail, with status 3, when the formula has no exact OMML form, instead of approximating. |

For ODF, which writes the MathML `math` element of a formula object, with the StarMath and TeX annotations, and `display="block"` with `--display`:

| Option | Meaning |
| --- | --- |
| `--strict` | Fail, with status 3, when the formula has no exact ODF form, instead of approximating. |

For SVG, PNG and PDF:

| Option | Meaning |
| --- | --- |
| `--font NAME` | `katex`, `stix` (default) or `plex`. |
| `--size POINTS` | The nominal size, 1 to 512 points (20 by default). |
| `--padding POINTS` | Space around the formula (2 by default). |
| `--scale N` | PNG pixels per point, up to 8 (2 by default). |
| `--color COLOR` | The foreground colour, `#rgb`, `#rrggbb` or `#rrggbbaa` (the `#` may be left out); black by default. |
| `--background COLOR` | The background of a PNG or SVG, in the same forms (transparent by default). PDF has none. |
| `--no-system-fonts` | Fail, with status 3, on a text character that the font lacks (`\text{試}`), instead of drawing it with an installed font. The output is then the same on every system. |

`-o PATH` (or `--output PATH`) writes to a file instead of standard output.

Every command shows its options with `--help`. A value can also follow an equals sign, as in `--format=svg`. `--` ends the options, for a file whose name starts with a hyphen.

## Messages

Messages go to standard error only. The diagnostics of a formula come one per line, as `error: CODE at START..<END: MESSAGE` with the span in UTF-8 bytes; other errors start with `swift-math:`. With `--diagnostics json`, `check` and `render` write one JSON object per line instead:

```json
{"code":"invalidSyntax","kind":"diagnostic","message":"Unterminated math argument; expected }","severity":"error","span":[8,9],"version":1}
{"code":"inputOutput","kind":"diagnostic","message":"cannot read a.tex: no such file or directory","severity":"error","status":2,"version":1}
```

| Member | Meaning |
| --- | --- |
| `code` | The diagnostic's code, or for other errors `usage`, `source` (not UTF-8), `inputOutput`, `unsupported`, `limit` or `drawing`. |
| `severity` | `error`, `warning` or `note`. |
| `span` | The first and the past-the-end UTF-8 byte in the formula, when the message is about a place. |
| `status` | The exit status, on an error that is not a diagnostic of the formula. |

## Exit status

| Status | Meaning |
| --- | --- |
| 0 | Success. |
| 2 | A usage error, an input file that cannot be read, or a formula that is not valid KaTeX, such as `\frac{a` or an undefined command. |
| 3 | A valid formula that the engine does not support, in the source (such as a character outside its fonts) or in the output (such as a formula without an exact Typst, OMML or ODF form under `--strict`). |
| 4 | The input is larger than 64 KiB, or the formula exceeds one of the engine's budgets, such as `--max-expand`. |
| 70 | Drawing or writing the output failed. |
