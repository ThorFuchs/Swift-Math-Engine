import Foundation

/// Source-selected marks with shared logical and physical enclosure behavior.
public enum EnclosureKind: String, Codable, Hashable, Sendable {
    case cancel = "\\cancel", bcancel = "\\bcancel", xcancel = "\\xcancel", sout = "\\sout", phase = "\\phase", angl = "\\angl"
    public var mathMLNotation: String {
        switch self {
        case .cancel: "updiagonalstrike"
        case .bcancel: "downdiagonalstrike"
        case .xcancel: "updiagonalstrike downdiagonalstrike"
        case .sout: "horizontalstrike"
        case .phase: "phasorangle"
        case .angl: "actuarial"
        }
    }
}

/// Authenticated source presentation attached to a transparent mathematical row.
public struct PresentationIntent: Codable, Hashable, Sendable {
    public let command: String
    public let specification: String
    public let borderSpecification: String?
    public let borderColor: DisplayColor?
    public let borderArgumentTokenIDs: [UInt32]
    public var isBox: Bool { command == "\\colorbox" || command == "\\fcolorbox" || command == "\\fbox" }
    public var usesForegroundBorder: Bool { command == "\\fbox" }
    public var enclosure: EnclosureKind? { EnclosureKind(rawValue: command) }
    public var preservesInheritedPaint: Bool { isBox || enclosure != nil }
    public let color: DisplayColor
    public let commandTokenID: UInt32
    public let argumentTokenIDs: [UInt32]
    public let bodyBraceTokenIDs: [UInt32]
    public init(command: String, specification: String, color: DisplayColor,
                commandTokenID: UInt32, argumentTokenIDs: [UInt32], bodyBraceTokenIDs: [UInt32] = [],
                borderSpecification: String? = nil, borderColor: DisplayColor? = nil, borderArgumentTokenIDs: [UInt32] = []) {
        self.command = command; self.specification = specification; self.color = color
        self.borderSpecification = borderSpecification; self.borderColor = borderColor; self.borderArgumentTokenIDs = borderArgumentTokenIDs
        self.commandTokenID = commandTokenID; self.argumentTokenIDs = argumentTokenIDs; self.bodyBraceTokenIDs = bodyBraceTokenIDs
    }
}

extension DisplayColor {
    /// KaTeX accepts CSS color names and #RGB[A], #RRGGBB[AA], or bare RRGGBB.
    /// Unknown CSS names remain unsupported rather than being resolved by a system font or browser.
    public static func isValidSyntax(_ specification: String) -> Bool {
        guard specification.utf8.allSatisfy({ $0 < 128 }) else { return false }
        let bytes = Array(specification.lowercased().utf8)
        guard !bytes.isEmpty else { return false }
        func isHex(_ byte: UInt8) -> Bool { (48...57).contains(byte) || (97...102).contains(byte) }
        if bytes[0] == 35 { return [3, 4, 6, 8].contains(bytes.count - 1) && bytes.dropFirst().allSatisfy(isHex) }
        return bytes.allSatisfy { (97...122).contains($0) } || (bytes.count == 6 && bytes.allSatisfy(isHex))
    }
    public static func parse(_ specification: String) -> DisplayColor? {
        guard isValidSyntax(specification) else { return nil }
        var value = specification.lowercased()
        if value == "transparent" { return .init(red: 0, green: 0, blue: 0, alpha: 0) }
        if let named = cssColors[value] { value = "#" + named }
        if !value.hasPrefix("#") {
            guard value.utf8.count == 6 else { return nil }
            value = "#" + value
        }
        var digits = String(value.dropFirst())
        guard [3, 4, 6, 8].contains(digits.utf8.count), digits.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        if digits.count == 3 || digits.count == 4 { digits = digits.map { String(repeating: String($0), count: 2) }.joined() }
        if digits.count == 6 { digits += "ff" }
        guard let bits = UInt32(digits, radix: 16) else { return nil }
        return .init(red: UInt8((bits >> 24) & 255), green: UInt8((bits >> 16) & 255), blue: UInt8((bits >> 8) & 255), alpha: UInt8(bits & 255))
    }

    public var cssHex: String {
        alpha == 255 ? String(format: "#%02x%02x%02x", red, green, blue)
                     : String(format: "#%02x%02x%02x%02x", red, green, blue, alpha)
    }

    private static let cssColors: [String: String] = [
        "aliceblue": "f0f8ff",
        "antiquewhite": "faebd7",
        "aqua": "00ffff",
        "aquamarine": "7fffd4",
        "azure": "f0ffff",
        "beige": "f5f5dc",
        "bisque": "ffe4c4",
        "black": "000000",
        "blanchedalmond": "ffebcd",
        "blue": "0000ff",
        "blueviolet": "8a2be2",
        "brown": "a52a2a",
        "burlywood": "deb887",
        "cadetblue": "5f9ea0",
        "chartreuse": "7fff00",
        "chocolate": "d2691e",
        "coral": "ff7f50",
        "cornflowerblue": "6495ed",
        "cornsilk": "fff8dc",
        "crimson": "dc143c",
        "cyan": "00ffff",
        "darkblue": "00008b",
        "darkcyan": "008b8b",
        "darkgoldenrod": "b8860b",
        "darkgray": "a9a9a9",
        "darkgreen": "006400",
        "darkgrey": "a9a9a9",
        "darkkhaki": "bdb76b",
        "darkmagenta": "8b008b",
        "darkolivegreen": "556b2f",
        "darkorange": "ff8c00",
        "darkorchid": "9932cc",
        "darkred": "8b0000",
        "darksalmon": "e9967a",
        "darkseagreen": "8fbc8f",
        "darkslateblue": "483d8b",
        "darkslategray": "2f4f4f",
        "darkslategrey": "2f4f4f",
        "darkturquoise": "00ced1",
        "darkviolet": "9400d3",
        "deeppink": "ff1493",
        "deepskyblue": "00bfff",
        "dimgray": "696969",
        "dimgrey": "696969",
        "dodgerblue": "1e90ff",
        "firebrick": "b22222",
        "floralwhite": "fffaf0",
        "forestgreen": "228b22",
        "fuchsia": "ff00ff",
        "gainsboro": "dcdcdc",
        "ghostwhite": "f8f8ff",
        "gold": "ffd700",
        "goldenrod": "daa520",
        "gray": "808080",
        "green": "008000",
        "greenyellow": "adff2f",
        "grey": "808080",
        "honeydew": "f0fff0",
        "hotpink": "ff69b4",
        "indianred": "cd5c5c",
        "indigo": "4b0082",
        "ivory": "fffff0",
        "khaki": "f0e68c",
        "lavender": "e6e6fa",
        "lavenderblush": "fff0f5",
        "lawngreen": "7cfc00",
        "lemonchiffon": "fffacd",
        "lightblue": "add8e6",
        "lightcoral": "f08080",
        "lightcyan": "e0ffff",
        "lightgoldenrodyellow": "fafad2",
        "lightgray": "d3d3d3",
        "lightgreen": "90ee90",
        "lightgrey": "d3d3d3",
        "lightpink": "ffb6c1",
        "lightsalmon": "ffa07a",
        "lightseagreen": "20b2aa",
        "lightskyblue": "87cefa",
        "lightslategray": "778899",
        "lightslategrey": "778899",
        "lightsteelblue": "b0c4de",
        "lightyellow": "ffffe0",
        "lime": "00ff00",
        "limegreen": "32cd32",
        "linen": "faf0e6",
        "magenta": "ff00ff",
        "maroon": "800000",
        "mediumaquamarine": "66cdaa",
        "mediumblue": "0000cd",
        "mediumorchid": "ba55d3",
        "mediumpurple": "9370db",
        "mediumseagreen": "3cb371",
        "mediumslateblue": "7b68ee",
        "mediumspringgreen": "00fa9a",
        "mediumturquoise": "48d1cc",
        "mediumvioletred": "c71585",
        "midnightblue": "191970",
        "mintcream": "f5fffa",
        "mistyrose": "ffe4e1",
        "moccasin": "ffe4b5",
        "navajowhite": "ffdead",
        "navy": "000080",
        "oldlace": "fdf5e6",
        "olive": "808000",
        "olivedrab": "6b8e23",
        "orange": "ffa500",
        "orangered": "ff4500",
        "orchid": "da70d6",
        "palegoldenrod": "eee8aa",
        "palegreen": "98fb98",
        "paleturquoise": "afeeee",
        "palevioletred": "db7093",
        "papayawhip": "ffefd5",
        "peachpuff": "ffdab9",
        "peru": "cd853f",
        "pink": "ffc0cb",
        "plum": "dda0dd",
        "powderblue": "b0e0e6",
        "purple": "800080",
        "rebeccapurple": "663399",
        "red": "ff0000",
        "rosybrown": "bc8f8f",
        "royalblue": "4169e1",
        "saddlebrown": "8b4513",
        "salmon": "fa8072",
        "sandybrown": "f4a460",
        "seagreen": "2e8b57",
        "seashell": "fff5ee",
        "sienna": "a0522d",
        "silver": "c0c0c0",
        "skyblue": "87ceeb",
        "slateblue": "6a5acd",
        "slategray": "708090",
        "slategrey": "708090",
        "snow": "fffafa",
        "springgreen": "00ff7f",
        "steelblue": "4682b4",
        "tan": "d2b48c",
        "teal": "008080",
        "thistle": "d8bfd8",
        "tomato": "ff6347",
        "turquoise": "40e0d0",
        "violet": "ee82ee",
        "wheat": "f5deb3",
        "white": "ffffff",
        "whitesmoke": "f5f5f5",
        "yellow": "ffff00",
        "yellowgreen": "9acd32",
    ]
}

/// Applies explicit source paint without changing geometry or caller foreground.
package enum PresentationPaint {
    package static func resolved(_ notation: ValidatedNotationDocument) -> [NodeID: DisplayColor] {
        let nodes = Dictionary(uniqueKeysWithValues: notation.draft.nodes.map { ($0.id, $0) })
        var pending: [(NodeID, DisplayColor?)] = [(notation.draft.root, nil)], result: [NodeID: DisplayColor] = [:]
        while let (id, inherited) = pending.popLast(), let node = nodes[id] {
            let color = node.presentationIntent.flatMap { $0.preservesInheritedPaint ? nil : $0.color } ?? inherited
            if let color { result[id] = color }
            for child in node.kind.children { pending.append((child, color)) }
        }
        return result
    }
    package static func apply(_ original: [DisplayOperation], notation: ValidatedNotationDocument) throws -> (operations: [DisplayOperation], indices: [Int]) {
        let colors = resolved(notation)
        guard !colors.isEmpty else { return (original, Array(original.indices)) }
        var operations: [DisplayOperation] = [], indices: [Int] = []
        var explicit = false, stack: [Bool] = []
        for op in original {
            switch op {
            case .pushState: stack.append(explicit)
            case .popState: explicit = stack.popLast() ?? false
            case .setFillColor: explicit = true
            default: break
            }
            let id: NodeID?
            switch op {
            case .glyphs(let run): id = run.node
            case .fillRule(_, let node), .fillPath(_, let node): id = node
            default: id = nil
            }
            if !explicit, let id, let color = colors[id] {
                guard operations.count <= notation.budgets.drawOperations - 4 else { throw ContractError.limitExceeded("paint operations") }
                operations.append(.pushState); operations.append(.setFillColor(color))
                indices.append(operations.count); operations.append(op); operations.append(.popState)
            } else {
                guard operations.count < notation.budgets.drawOperations else { throw ContractError.limitExceeded("paint operations") }
                indices.append(operations.count); operations.append(op)
            }
        }
        return (operations, indices)
    }
}
