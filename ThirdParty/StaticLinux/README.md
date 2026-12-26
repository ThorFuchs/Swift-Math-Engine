# Libraries in the finished Linux programs

`Scripts/CLI/package_cli.py` links the Linux `swift-math` statically. These are the licences of what goes into it besides
the packages in `Package.resolved`; the script adds them to the archive. `versions.txt` in the archive lists the Alpine
packages of that build.

| From | Libraries |
| --- | --- |
| Swift's static Linux SDK | Swift runtime and Foundation, ICU, LLVM's C++ runtime, musl, musl-fts, mimalloc |
| Alpine Linux 3.22 packages, unmodified | cairo, pixman, Fontconfig, FreeType, HarfBuzz, graphite2, libpng, zlib, expat, brotli, bzip2 |

cairo and graphite2 are used under the Mozilla Public License (`MPL-1.1.txt`). Their source code is available from
<https://cairographics.org/releases/> and <https://github.com/silnrsi/graphite/releases>, and as Alpine builds it, with its
patches, from <https://gitlab.alpinelinux.org/alpine/aports>, branch `3.22-stable`, `main/cairo` and `main/graphite2`.

Portions of this software are copyright © The FreeType Project (<https://freetype.org>). All rights reserved.
