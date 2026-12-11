extension CoreExporter {
    /// The `data-*` attributes the stylesheet selects on. Every other one is
    /// provenance or classification that no browser reads.
    private static func isStyled(_ name: Substring) -> Bool {
        name == "data-swiftmath-presentation" || name == "data-placement"
            || name == "data-swiftmath-authored-style" || name.hasPrefix("data-swiftmath-rule-")
    }

    /// Drops the unstyled `data-*` attributes. The exporter escapes every
    /// double quote in text and attribute values, so ` data-name="` only ever
    /// opens an attribute and the next double quote closes it.
    package static func slim(_ markup: String) -> String {
        let bytes = Array(markup.utf8)
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        let opener = Array(" data-".utf8)
        var i = 0
        func isNameByte(_ b: UInt8) -> Bool { (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 45 }
        while i < bytes.count {
            if bytes[i] == 32, i + opener.count < bytes.count, Array(bytes[i..<i + opener.count]) == opener {
                var j = i + 1
                while j < bytes.count, isNameByte(bytes[j]) { j += 1 }
                if j + 1 < bytes.count, bytes[j] == 61, bytes[j + 1] == 34,
                   let close = bytes[(j + 2)...].firstIndex(of: 34) {
                    let name = Substring(decoding: bytes[(i + 1)..<j], as: UTF8.self)
                    if isStyled(name) { result += bytes[i...close] }
                    i = close + 1
                    continue
                }
            }
            result.append(bytes[i]); i += 1
        }
        return String(decoding: result, as: UTF8.self)
    }
}
