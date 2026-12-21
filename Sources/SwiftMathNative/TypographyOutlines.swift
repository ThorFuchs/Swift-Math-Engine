#if SWIFT_MATH_TYPOGRAPHY_OUTLINES
import Foundation
import Synchronization
import SwiftMathModel
import SwiftMathDigest
import SwiftMathFontData
import SwiftMathKaTeXResources
import SwiftMathOpenTypeResources
import Typography

/// Stage B migration experiment (Swift-Math-Engine #20): glyph contours of the
/// package's own pinned fonts come from Swift-Typography's
/// `OutlineFace(bytes:identity:)`, keyed by the admitted resource's SHA-256,
/// face index and PostScript name. Installed system fonts (text fallback) are
/// not pinned bytes and stay on CoreText. Metrics, ink and layout are unchanged.
enum TypographyOutlines {
    private static let faces = Mutex<[String: OutlineFace]>([:])
    private static let pinned: [String: Data] = {
        var sources: [() throws -> Data] = []
        for face in KaTeXFace.allCases where face != .stixFallback {
            if let url = KaTeXFontAssets.fontURL(fileName: face.fileName) { sources.append { try Data(contentsOf: url) } }
        }
        for face in OpenTypeMathFace.allCases { sources.append { try OpenTypeMathResources.mathData(face) } }
        for face in OpenTypeTextFace.allCases { sources.append { try OpenTypeMathResources.textData(face) } }
        var bytes: [String: Data] = [:]
        for source in sources {
            guard let data = try? source() else { continue }
            bytes[Digest.hex(Digest.sha256(data))] = data
        }
        return bytes
    }()

    /// The Swift-Typography face for a pinned resource, or nil for a font this package does not ship.
    static func face(for resource: FontResource) throws -> OutlineFace? {
        let sha = resource.binarySHA256.hex
        if let hit = faces.withLock({ $0[sha] }) { return hit }
        guard let data = pinned[sha] else { return nil }
        let face: OutlineFace
        do {
            face = try OutlineFace(bytes: data, identity: SuppliedFaceIdentity(
                sha256: sha, faceIndex: resource.faceIndex, postScriptName: resource.postScriptName))
        } catch {
            throw ContractError.invalid("Swift-Typography refused the admitted font: \(error)")
        }
        faces.withLock { $0[sha] = face }
        return face
    }

    /// The glyph's contours at `size`, y-up, quadratic segments raised to cubic as on the CoreText path.
    static func path(_ face: OutlineFace, glyph: GlyphID, size: DrawingPoints, unitsPerEm: Double) throws -> [PathElement] {
        let outline: GlyphOutline
        do { outline = try face.outline(glyph: glyph.rawValue) } catch {
            throw ContractError.invalid("Swift-Typography could not load the glyph outline: \(error)")
        }
        let scale = size.value / unitsPerEm
        func point(_ x: Double, _ y: Double) throws -> MathPoint {
            MathPoint(x: try DrawingPoints(x * scale), y: try DrawingPoints(y * scale))
        }
        var result: [PathElement] = []
        var current = (x: 0.0, y: 0.0)
        for element in outline.path {
            switch element {
            case .move(let p):
                current = (p.x, p.y); result.append(.move(try point(p.x, p.y)))
            case .line(let p):
                current = (p.x, p.y); result.append(.line(try point(p.x, p.y)))
            case .quadratic(let q, let e):
                let a = (x: current.x + (q.x - current.x) * (2.0 / 3.0), y: current.y + (q.y - current.y) * (2.0 / 3.0))
                let b = (x: e.x + (q.x - e.x) * (2.0 / 3.0), y: e.y + (q.y - e.y) * (2.0 / 3.0))
                current = (e.x, e.y)
                result.append(.cubic(control1: try point(a.x, a.y), control2: try point(b.x, b.y), end: try point(e.x, e.y)))
            case .cubic(let c1, let c2, let e):
                current = (e.x, e.y)
                result.append(.cubic(control1: try point(c1.x, c1.y), control2: try point(c2.x, c2.y), end: try point(e.x, e.y)))
            case .close:
                result.append(.close)
            }
        }
        return result
    }
}
#endif
