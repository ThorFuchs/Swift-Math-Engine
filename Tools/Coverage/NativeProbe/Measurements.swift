// `NativeCoverageProbe --dump-measurements <out.json>`: the CoreText
// observations the native font owners make, for every glyph of the pinned
// fonts. They let the portable layout run on Linux with the same numbers.
import Foundation
import CoreText
import CoreGraphics
import SwiftMathModel
import SwiftMathFontData
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources

func dumpMeasurements(to path: String) throws {
    func rect(_ r: CGRect, scale: Double) -> [Double]? {
        r.isNull || r.isInfinite ? nil : [Double(r.minX) * scale, Double(r.minY) * scale, Double(r.width) * scale, Double(r.height) * scale]
    }
    var katex: [String: [[String: AnyEncodable]]] = [:]
    for face in KaTeXFace.allCases {
        guard let url = KaTeXFontAssets.fontURL(fileName: face.fileName) else { continue }
        let data = try Data(contentsOf: url)
        guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider) else { continue }
        let font = CTFontCreateWithGraphicsFont(cg, 1000, nil, nil)
        let set = CTFontCopyCharacterSet(font) as CharacterSet
        var rows: [[String: AnyEncodable]] = []
        for scalar in UInt32(0)...UInt32(0xffff) {
            guard let u = Unicode.Scalar(scalar), set.contains(u) else { continue }
            var character = UniChar(scalar), glyph = CGGlyph(0)
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), glyph != 0 else { continue }
            var advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
            let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
            rows.append(["s": .init(scalar), "g": .init(glyph), "a": .init(Double(advance.width)), "h": .init(Double(advance.height)), "i": .init(rect(ink, scale: 1))])
        }
        katex[face.rawValue] = rows
    }
    var openType: [String: [[String: AnyEncodable]]] = [:]
    var sources: [(String, Data)] = [("math", try OpenTypeMathResources.stixData())]
    for face in OpenTypeTextFace.allCases { sources.append(("text-" + face.rawValue, try OpenTypeMathResources.stixTextData(face))) }
    for (name, data) in sources {
        guard let provider = CGDataProvider(data: data as CFData), let cg = CGFont(provider) else { continue }
        let font = CTFontCreateWithGraphicsFont(cg, 1000, nil, nil)
        let scale = Double(CTFontGetUnitsPerEm(font)) / 1000
        var rows: [[String: AnyEncodable]] = []
        for raw in 1..<CTFontGetGlyphCount(font) {
            var glyph = CGGlyph(raw), advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
            let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
            rows.append(["g": .init(glyph), "a": .init(Double(advance.width) * scale), "h": .init(Double(advance.height)), "i": .init(rect(ink, scale: scale))])
        }
        openType[name] = rows
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let payload: [String: AnyEncodable] = ["katex": .init(katex), "opentype": .init(openType)]
    try encoder.encode(payload).write(to: URL(fileURLWithPath: path))
}

struct AnyEncodable: Encodable {
    let encodeValue: (Encoder) throws -> Void
    init<T: Encodable>(_ value: T) { encodeValue = value.encode }
    func encode(to encoder: Encoder) throws { try encodeValue(encoder) }
}
