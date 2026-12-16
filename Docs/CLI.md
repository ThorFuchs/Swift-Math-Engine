# The `swift-math` command

`swift-math` checks KaTeX formulas and renders them as MathML, Typst, SVG, PNG or PDF from the command line. It is the package's executable product and builds on macOS and Linux.

```bash
swift run swift-math version
swift build -c release --product swift-math   # .build/release/swift-math
```

## Commands

```text
swift-math check [FILE|-] [--display] [--macro NAME=BODY]...
swift-math render [FILE|-] --format mathml|typst|svg|png|pdf [options]
swift-math version
```

Both commands read one formula, without math delimiters such as `$`, from `FILE` or from standard input (`-` or no file). One trailing newline is not part of the formula, so `echo` works. The input is UTF-8 and at most 64 KiB.

### check

Parses the formula as the renderer does and reports every problem on standard error, with its code and its span in UTF-8 bytes. It writes nothing on success.

```bash
$ echo '\frac{a}{b' | swift-math check
error: invalidSyntax at 8..<9: Unterminated math argument; expected }
```

`check` takes only `--display` and `--macro`; it exits with status 2 when the formula has a problem.

### render

Renders the formula in the format given by `--format` and writes it to standard output, or to the file given by `-o`. Warnings, such as a Typst approximation, go to standard error.

```bash
echo '\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}' | swift-math render --format png --display -o gauss.png
echo 'x^2 + \frac{1}{\sqrt{x}}' | swift-math render --format typst --display     # $ x^(2)\+frac(1, sqrt(x)) $
echo 'E = mc^2' | swift-math render --format mathml --stylesheet math.css > formula.mathml
```

### version

Prints the version and the KaTeX version whose input it reads, such as `swift-math 1.0.0-rc.2 (KaTeX 0.19.1 input)`.

## Options

KaTeX's render options, for every format:

| Option | Meaning |
| --- | --- |
| `--display` | Display style instead of inline. |
| `--macro NAME=BODY` | A macro, as KaTeX's `macros` option, such as `'\RR=\mathbb{R}'`. May be repeated. |
| `--no-throw` | Draw a formula that does not parse as its source text in the error colour instead of failing (KaTeX's `throwOnError: false`). |
| `--error-color RGB` | The error colour, `#rgb` or `#rrggbb`; `#cc0000` by default. |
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

For SVG, PNG and PDF:

| Option | Meaning |
| --- | --- |
| `--font NAME` | `katex`, `stix` (default) or `plex`. |
| `--size POINTS` | The nominal size, 1 to 512 points (20 by default). |
| `--padding POINTS` | Space around the formula (2 by default). |
| `--scale N` | PNG pixels per point, up to 8 (2 by default). |
| `--color RRGGBB[AA]` | The foreground colour (black by default). |
| `--background RRGGBB[AA]` | The background of a PNG or SVG (transparent by default). PDF has none. |

`-o PATH` (or `--output PATH`) writes to a file instead of standard output.

## Exit status

| Status | Meaning |
| --- | --- |
| 0 | Success. |
| 2 | A usage error, or a source that does not parse, is not supported or exceeds a budget. The diagnostics are on standard error. |
| 3 | The formula parses but cannot be laid out or exported, such as a formula without an exact Typst form under `--strict`. |
| 4 | The input is larger than 64 KiB. |
| 70 | Drawing or writing the output failed. |
