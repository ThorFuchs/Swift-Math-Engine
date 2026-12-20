# Public API baseline

These lists record the public API, one file per module and platform:

- `linux/`: `SwiftMathML`, `SwiftMathNative`, `SwiftMathLanguageService`, `SwiftMathEditing`, `SwiftMathReference`, `SwiftMathTypst`, `SwiftMathOMML`, `SwiftMathODF` and `SwiftMathModel`, which they re-export.
- `macos/`: the same modules, plus `SwiftMathSwiftUI` and `SwiftMathQuartz`, which `SwiftMathNative` and `SwiftMathSwiftUI` re-export.

Each line is a public declaration (`Path: declaration`) or a protocol conformance (`Path: conforms to Protocol`). `Tools/API/api.py` builds the lists from the compiler's symbol graphs. CI compares them with these files on Linux and on macOS, and any difference fails. It also fails when a public declaration has no documentation comment, and when the comment of a function, initializer or subscript leaves out `- Parameters:`, `- Returns:` or `- Throws:` where they apply. Witnesses of `Codable` and `Hashable` are exempt: their protocols document them.

After a deliberate API change, run `python3 Tools/API/api.py --update` on the platform concerned, note the change in `CHANGELOG.md` and commit the new lists. CI also keeps the lists it measured as the `public-api-linux` and `public-api-macos` artifacts. Since 1.0.0 the lists are the stable API: a removed or changed line breaks clients and needs a new major version, while an added line needs a new minor version.
