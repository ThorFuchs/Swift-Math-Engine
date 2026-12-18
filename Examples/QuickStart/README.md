# Quick start

The smallest program that uses Swift Math Engine: it renders one formula as
Presentation MathML, Typst, SVG, PNG and PDF. It runs on macOS and Linux.

```bash
cd Examples/QuickStart
swift run QuickStart                                   # the Gaussian integral
swift run QuickStart '\sum_{n=1}^\infty \frac{1}{n^2} = \frac{\pi^2}{6}'
```

```text
MathML: <math xmlns="http://www.w3.org/1998/Math/MathML" display="block" class=" …
Typst:  $ \∫_(\−\∞)^(\∞)e^(\−x^(2))thin d x\=sqrt(\π) $ (exact)
Wrote  quickstart-output/formula.svg (14590 bytes)
Wrote  quickstart-output/formula.png (5894 bytes)
Wrote  quickstart-output/formula.pdf (3758 bytes)
```

[`Sources/QuickStart/main.swift`](Sources/QuickStart/main.swift) is the whole
program. In your own package, depend on the engine by URL instead of by path:

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", from: "1.0.0")
```

On Linux, install the native dependencies first (Debian and Ubuntu names):
`libfreetype-dev libharfbuzz-dev libcairo2-dev libfontconfig-dev pkg-config`.

For a whole app, see the [SwiftMath Gallery](../SwiftMathGallery/README.md).
