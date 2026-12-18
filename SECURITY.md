# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub: open the repository's **Security** tab and choose **Report a vulnerability**. Do not open a public issue for them.

Include the input that triggers the problem (the TeX source, the render options and budgets, and the product: `SwiftMathML`, `SwiftMathNative` or `SwiftMathSwiftUI`), the platform, and what happens. The maintainer aims to answer within a week. Once a fix is released, the advisory is published with credit to the reporter unless they prefer otherwise.

## Supported versions

Fixes go into the latest minor release of the current major version, 1.x.

## What counts as a vulnerability

The engine is meant to render TeX from untrusted sources, such as user-written formulas in an app or on a server. So these are vulnerabilities:

- A crash, hang, or unbounded memory or time use caused by an input within the default `EngineBudgets` and `maxExpand`. The budgets bound source size, tokens, macro expansions, nodes, nesting depth and draw operations; an input that escapes them is a bug.
- MathML output that lets the input inject markup, attributes or styles into the embedding page beyond what the formula describes.
- A command gated by `TrustPolicy` (`\href`, `\url`, `\htmlClass`, `\htmlId`, `\htmlStyle`, `\htmlData`) taking effect, or a URL with a protocol outside the policy getting through, when the policy does not allow it.
- Reading files, fonts or network resources other than the fonts bundled with the package and, for text characters those fonts lack, the fonts installed on the system (`TextFallback`; off with `textFallback: .disabled`).

These are not vulnerabilities in themselves:

- Resource use that stays within budgets the caller raised, or after the caller lifted `maxExpand`.
- Rendering that differs from KaTeX. Please open a normal issue for that.
- Problems in content a caller marks as trusted with `TrustPolicy.all`.
