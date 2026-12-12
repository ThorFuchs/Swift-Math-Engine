import Foundation

/// Authenticated finite operator expansions only. Helpers document the closed
/// scanner's source provenance; this does not enable author macro definitions.
package struct OperatorBuiltinDefinition: Codable, Hashable, Sendable {
    package let macroName: String
    package let path: String
    package let blobSHA: String
    package let line: Int
    package let replacement: SourceDocument
    package let helpers: [String]
    package init(macroName: String) throws {
        guard let value = Self.definitions[macroName] else { throw ContractError.invalid("Unknown finite operator expansion") }
        self.macroName = macroName; path = value.2
        blobSHA = path == "src/macros.ts" ? "02532b2d49256c9c55a5c9ad88c2d0735ee1b58f" : "bf84b6626ea5cefd235362f5afb4cb66be17760f"
        line = value.0; helpers = value.3
        replacement = .init(key: .init(documentID: "katex:" + EngineContract.katexCommit + ":" + path + ":" + macroName, revision: 1),
            text: value.1, profile: .katex019)
    }
    package var definitionSpan: SourceSpan { .init(source: replacement.key, start: 0, end: replacement.text.utf8.count) }
    package func validate() throws {
        guard self == (try Self(macroName: macroName)) else { throw ContractError.invalid("Finite operator definition/provenance changed") }
    }
    package static let names = ["\\limsup", "\\liminf", "\\injlim", "\\projlim", "\\argmin", "\\argmax", "\\plim", "\\operatorname", "\\DOTSB"]
    private static let definitions: [String: (Int, String, String, [String])] = [
        "\\limsup": (760, "\\DOTSB\\operatorname*{lim\\,sup}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\liminf": (761, "\\DOTSB\\operatorname*{lim\\,inf}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\injlim": (765, "\\DOTSB\\operatorname*{inj\\,lim}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\projlim": (766, "\\DOTSB\\operatorname*{proj\\,lim}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\argmin": (912, "\\DOTSB\\operatorname*{arg\\,min}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\argmax": (913, "\\DOTSB\\operatorname*{arg\\,max}", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "thin3mu"]),
        "\\plim": (914, "\\DOTSB\\mathop{\\operatorname{plim}}\\limits", "src/macros.ts", ["DOTSB→relax", "operatorname→@ifstar", "limits"]),
        "\\operatorname": (160, "\\@ifstar\\operatornamewithlimits\\operatorname@", "src/functions/operatorname.ts", ["@ifstar→@ifnextchar/@firstoftwo"]),
        "\\DOTSB": (538, "\\relax", "src/macros.ts", [])
    ]
    private enum CodingKeys: CodingKey { case macroName, path, blobSHA, line, replacement, helpers }
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        macroName = try c.decode(String.self, forKey: .macroName); path = try c.decode(String.self, forKey: .path)
        blobSHA = try c.decode(String.self, forKey: .blobSHA); line = try c.decode(Int.self, forKey: .line)
        replacement = try c.decode(SourceDocument.self, forKey: .replacement); helpers = try c.decode([String].self, forKey: .helpers)
        try validate()
    }
}
