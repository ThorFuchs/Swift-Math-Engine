# Finished programs

`Scripts/CLI/package_cli.py` builds `swift-math` for people without Swift. Each archive holds the program, the resource bundles it reads beside itself (fonts, metrics, the command catalog) and the licenses of what it is built from. The workflow `CLI programs` builds the three archives, installs them on fresh systems and keeps them for 30 days. It publishes nothing.

| Archive | Runs on |
| --- | --- |
| `macos-arm64` | macOS 15 and newer, Apple silicon |
| `linux-x86_64`, `linux-arm64` | any distribution: linked statically, no system libraries |

All output formats and font sets work in all three. The Linux program still uses the fonts installed on the system for text characters that the shipped fonts lack; without any, it refuses such a formula with status 3.

## The Linux build

Swift's static Linux SDK links against musl. cairo, Fontconfig, FreeType and HarfBuzz therefore come from Alpine Linux, which builds them for musl. `Scripts/CLI/static-libraries.sh` collects them in an Alpine container, and `package_cli.py` links them:

```bash
docker run --rm -v "$PWD:/swift-math" alpine:3.22 sh /swift-math/Scripts/CLI/static-libraries.sh /swift-math/.build/static-libraries
python3 Scripts/CLI/package_cli.py   # Swift 6.4.2 with the static Linux SDK of the same release
```

`ThirdParty/StaticLinux` holds the licenses of these libraries. When an Alpine package changes its license, update the text there.

## With a release

Optional, and no release gate.

1. Dispatch `CLI programs` on the release tag and download the archives with `gh run download RUN --pattern 'swift-math-program-*'`.
2. On a Mac with a "Developer ID Application" certificate and a stored notary login, sign and notarize the macOS archive:

   ```bash
   python3 Scripts/CLI/notarize_cli.py swift-math-VERSION-macos-arm64.tar.gz --output DIRECTORY
   ```

3. Attach the archive it writes, not the one from the workflow, together with the two Linux archives and the `.sha256` files.
4. Update the formula in [homebrew-tap](https://github.com/ThorFuchs/homebrew-tap). The program and its bundles must stay in one directory.

Certificate and login stay in the Mac's keychain.
