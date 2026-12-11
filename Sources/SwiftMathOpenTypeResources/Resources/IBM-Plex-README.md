# IBM Plex faces

Unmodified OpenType (CFF) files from https://github.com/IBM/plex at commit
`ba3013d72a8419a22c758cc51c44e04ac7ea565b`
(`packages/plex-{math,serif,sans,mono}/fonts/complete/otf`).

- IBM Plex Sans 3.006 and IBM Plex Mono 2.005 are the `\textsf` and `\texttt`
  text faces of both OpenType backends.
- IBM Plex Math 1.000 and IBM Plex Serif 3.006 are the math face and the roman
  text face of the `ibmPlex` backend. The Plex Math manifests and role files
  (`IBMPLEXMATH-*.json`) are generated from the font with
  `Tools/OpenTypeRoles/generate_roles.py` and `generate_manifests.py`.

## Errata

The font files stay unmodified. Six vertical glyph assemblies in IBM Plex Math
1.000 flag the cap as extender instead of the extender piece: ⌈ ⌉ ↑ ⇑ ⟰ ⤊
(their mirrored forms ⌊ ⌋ ↓ ⇓ are right). Followed as shipped, a tall `\lceil`
repeats its corner and a large `\uparrow` its head. `OpenTypeMathErrata`
corrects the flags when the font is read: the table is pinned to the SHA-256 of
this file and of its MATH table, states each record it corrects in full, and
refuses the font if a record differs. A test checks that the connector check in
`OpenTypeMathErrata.suspectedSwappedExtenders` finds exactly these entries.
The fault is reported upstream as https://github.com/IBM/plex/issues/748.

The license is `IBM-Plex-OFL.txt` (SIL Open Font License 1.1, Reserved Font
Name "Plex"), copied from `LICENSE.txt` at the same commit.

| File | PostScript name | Glyphs | SHA-256 |
|---|---|---:|---|
| IBMPlexMath-Regular.otf | IBMPlexMath-Regular | 7092 | `55b36d7d83fe8d319c02bb0dc63749e12a96c910c3aab4e7aaa18b7c176e4d2a` |
| IBMPlexMono-Bold.otf | IBMPlexMono-Bold | 1205 | `27a69e26eb871f52431f45fef5e938acd45e752d9132faaf38aa4a045168b3b6` |
| IBMPlexMono-BoldItalic.otf | IBMPlexMono-BoldItalic | 1185 | `f94a7d994e5aed3364744a9f9b047f1151a5bf69e380d2ff9abd4da51412f726` |
| IBMPlexMono-Italic.otf | IBMPlexMono-Italic | 1185 | `71a52792168111d6ed4263151fee8a2de652bd3623846ac14ad9d4234294d119` |
| IBMPlexMono-Regular.otf | IBMPlexMono | 1205 | `372fe8f8a459baef84ee346b0a478084e80c46bd299a0c27bcb0f3412f5a9d28` |
| IBMPlexSans-Bold.otf | IBMPlexSans-Bold | 1074 | `ccc611754dfd57859d66e75cd530e3d23aa94bba1a6ce34913ee6d98818b4899` |
| IBMPlexSans-BoldItalic.otf | IBMPlexSans-BoldItalic | 1066 | `ca79a477072cd68cfd97977929a12b469b4db01f523a479da80202e3a80df2eb` |
| IBMPlexSans-Italic.otf | IBMPlexSans-Italic | 1066 | `d53c7dd829098aba22956eb51d502d5df459b3b241827fc6c05ecfa3c4578f35` |
| IBMPlexSans-Regular.otf | IBMPlexSans | 1074 | `ddbbb4cf24c2d4297cb9ba36dd00c27cea3e9065bfb1777809c49ae18809da93` |
| IBMPlexSerif-Bold.otf | IBMPlexSerif-Bold | 1052 | `d1f84bef08b08400c45db0bd937e6014953f2561e8f140ec7a747484d8b1e56c` |
| IBMPlexSerif-BoldItalic.otf | IBMPlexSerif-BoldItalic | 1039 | `977d902a36ad0ddd0e363241115a5da0ce807177b2a40d3430b870592583b7ca` |
| IBMPlexSerif-Italic.otf | IBMPlexSerif-Italic | 1039 | `cf47ee3d19497d67f73a20578a8ab915cbfc107b68c07197b8bf4e1f0af47df0` |
| IBMPlexSerif-Regular.otf | IBMPlexSerif-Regular | 1052 | `7c4b1adfb874ac4190cc8cb68c2dd282e7a73f8ac6c7822d98bd89b9a534633e` |
