#!/usr/bin/env bash
# Renders the formula images of the README with this checkout's swift-math:
# Docs/Images/showcase/<name>-light.png and <name>-dark.png, for GitHub's light
# and dark themes. Run it from the repository root after a change that alters
# how these formulas are drawn:
#
#   bash Scripts/Docs/showcase.sh
#
# On Linux it needs the native dependencies of SwiftMathNative (see Docs/PLATFORMS.md).
set -euo pipefail

cd "$(dirname "$0")/../.."
swift build -c release --product swift-math >/dev/null
bin="$(swift build -c release --show-bin-path)/swift-math"
out=Docs/Images/showcase
mkdir -p "$out"
rm -f "$out"/*.png

# GitHub's text colours for its light and dark themes.
light='#1f2328'
dark='#e6edf3'

# render NAME FONT TEX: one formula in display style, in both themes.
render() {
    local name=$1 font=$2 tex=$3
    for theme in light dark; do
        local color=$light
        [[ $theme == dark ]] && color=$dark
        printf '%s' "$tex" | "$bin" render --format png --display --no-system-fonts \
            --font "$font" --size 22 --scale 2 --padding 6 --color "$color" \
            -o "$out/$name-$theme.png"
    done
}

# The showcase: what KaTeX input looks like when SwiftMath draws it.
render gauss katex '\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}'
render fourier katex '\hat f(\xi) = \int_{-\infty}^{\infty} f(x)\,e^{-2\pi i x \xi}\,dx'
render maxwell katex '\begin{aligned} \nabla \cdot \mathbf{E} &= \frac{\rho}{\varepsilon_0} & \nabla \times \mathbf{E} &= -\frac{\partial \mathbf{B}}{\partial t} \\ \nabla \cdot \mathbf{B} &= 0 & \nabla \times \mathbf{B} &= \mu_0 \mathbf{J} + \mu_0 \varepsilon_0 \frac{\partial \mathbf{E}}{\partial t} \end{aligned}'
render matrix katex 'A = \begin{pmatrix} a_{11} & a_{12} & \cdots & a_{1n} \\ a_{21} & a_{22} & \cdots & a_{2n} \\ \vdots & \vdots & \ddots & \vdots \\ a_{m1} & a_{m2} & \cdots & a_{mn} \end{pmatrix}'
render cases katex '|x| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{otherwise} \end{cases}'
render diagram katex '\begin{CD} A @>f>> B \\ @VgVV @VVhV \\ C @>>k> D \end{CD}'
render fraction katex '\phi = 1 + \cfrac{1}{1 + \cfrac{1}{1 + \cfrac{1}{1 + \cdots}}}'
render braces katex '\underbrace{\color{#0969da}{a + b} + \cdots + \color{#cf222e}{y + z}}_{26\ \text{letters}} \xrightarrow{\ \text{sum}\ } \boxed{S}'
render chemistry katex '\ce{Zn^2+ <=>[+ 2OH-][+ 2H+] Zn(OH)2 v <=>[+ 2OH-][+ 2H+] [Zn(OH)4]^2-}'

# One formula in each of the three fonts.
zeta='\zeta(s) = \sum_{n=1}^{\infty} \frac{1}{n^s} = \prod_{p\ \text{prime}} \frac{1}{1 - p^{-s}}, \quad f'"'"'(x) = \lim_{h \to 0} \frac{f(x+h) - f(x)}{h}'
render fonts-katex katex "$zeta"
render fonts-stix stix "$zeta"
render fonts-plex plex "$zeta"

echo "Wrote $(ls "$out" | wc -l | tr -d ' ') images to $out"
