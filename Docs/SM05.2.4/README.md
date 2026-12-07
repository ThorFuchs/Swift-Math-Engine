# OpenType text families

The shared OpenType text path selects the existing pinned STIX Two Text faces for Roman text. Sans-serif and monospace text use the already bundled KaTeX 0.19.0 SansSerif-Regular, SansSerif-Bold, SansSerif-Italic and Typewriter-Regular files. Each face is checked by SHA-256, PostScript name, glyph count and units per em; output retains its actual font and glyph identity. The KaTeX font inventory and SIL OFL notices remain in `RhoeMathKaTeXResources/Resources`.

CoreText on Apple platforms and HarfBuzz/FreeType on Linux shape the same explicitly selected face. They do not silently substitute a system font. The current font inventory has no sans bold-italic face or bold/italic typewriter face, and the bundled KaTeX faces have a limited glyph repertoire; unsupported styles and missing glyphs are refused. This selection does not authorize arbitrary custom fonts or extend the MathML Core policy.
