/// Primes, which an OpenType math font draws raised and small, ready to sit
/// beside the nucleus. In a superscript they take the font's script-style
/// variant (the `ssty` feature): the plain glyph there would be raised and
/// shrunk a second time. KaTeX's fonts draw `\prime` at full size and need no
/// variant. Nothing here changes the frozen manifests or their hashes.
package enum OpenTypeScriptPrimes {
    /// U+2032 PRIME (`\prime`, `'`), U+2033 DOUBLE PRIME, U+2034 TRIPLE PRIME
    /// and U+2057 QUADRUPLE PRIME.
    package static let scalars: [UInt32] = [0x2032, 0x2033, 0x2034, 0x2057]
}
