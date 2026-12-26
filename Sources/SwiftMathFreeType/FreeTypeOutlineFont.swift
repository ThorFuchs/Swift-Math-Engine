import Foundation
import CFreeType
import SwiftMathModel
import SwiftMathDigest
import Typography
#if os(Linux)
#if canImport(Glibc)
import Glibc
#else
import Musl
#endif
#else
import Darwin
#endif

/// Font bytes and native handles remain owned by this synchronous, thread-bound object.
package final class FreeTypeOutlineFont {
    package struct Observation {
        package let advance: Double
        package let inkX, inkY, inkWidth, inkHeight: Double
        package let path: [PathElement]
    }

    private var library: FT_Library?
    private var face: FT_Face?
    private var storage: UnsafeMutablePointer<UInt8>?
    private let owner = pthread_self()
    private var closed = false
    package let resource: FontResource
    /// Stored `glyf` header boxes, which CoreText reports as ink for TrueType faces.
    private let storedBoxes: [GlyphID: FT_BBox]?
    /// The same verified bytes as a Swift-Typography face: glyph lookup, advances, ink and
    /// contours of the pinned fonts (#20, M1, M2 and M4). FreeType is opened only for the
    /// installed system fonts used for text fallback.
    private let typography: OutlineFace?
    /// The Swift-Typography face of a pinned font, for shaping; nil for an installed system font.
    package var typographyFace: OutlineFace? { typography }

    package init(bytes: Data, resource: FontResource) throws {
        // Only an installed system font may be one face of a collection.
        let system = resource.id.rawValue.hasPrefix(SystemTextFallback.fontIDPrefix)
        guard !bytes.isEmpty, bytes.count <= 64 * 1024 * 1024, resource.faceIndex == 0 || system,
              resource.faceIndex <= 0xffff, resource.variations.isEmpty, resource.features.isEmpty,
              Digest.hex(Digest.sha256(bytes)) == resource.binarySHA256.hex else {
            throw ContractError.invalid("FreeType font bytes or configuration do not match the admitted resource")
        }
        self.resource = resource
        // Installed system fonts only; the pinned fonts' boxes come from Swift-Typography.
        storedBoxes = system && !bytes.starts(with: Array("ttcf".utf8)) ? storedGlyphBoxes(bytes) : nil
        if system {
            typography = nil
        } else {
            do {
                typography = try OutlineFace(bytes: bytes, identity: SuppliedFaceIdentity(
                    sha256: resource.binarySHA256.hex, faceIndex: resource.faceIndex, postScriptName: resource.postScriptName))
            } catch {
                throw ContractError.invalid("Swift-Typography refused the admitted font: \(error)")
            }
        }
        if let typography {
            guard typography.face.unitsPerEm == Int(resource.unitsPerEm) else {
                throw ContractError.invalid("Swift-Typography font identity mismatch")
            }
            return
        }
        let copy = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count)
        bytes.copyBytes(to: copy, count: bytes.count)
        storage = copy
        guard FT_Init_FreeType(&library) == 0, let library,
              FT_New_Memory_Face(library, copy, FT_Long(bytes.count), FT_Long(resource.faceIndex), &face) == 0,
              let face, let name = FT_Get_Postscript_Name(face),
              String(cString: name) == resource.postScriptName,
              face.pointee.num_glyphs == Int(resource.glyphCount),
              face.pointee.units_per_EM == resource.unitsPerEm,
              (face.pointee.face_flags & FT_Long(FT_FACE_FLAG_SCALABLE)) != 0,
              (face.pointee.face_flags & FT_Long(FT_FACE_FLAG_MULTIPLE_MASTERS)) == 0,
              FT_Select_Charmap(face, FT_ENCODING_UNICODE) == 0 else {
            release()
            throw ContractError.invalid("FreeType font identity or configuration mismatch")
        }
    }

    deinit { release() }

    package func close() throws {
        try checkThread()
        release()
    }

    package func glyph(for scalar: UInt32) throws -> GlyphID {
        try checkThread()
        guard !closed, scalar <= 0x10ffff, !(0xd800...0xdfff).contains(scalar) else {
            throw ContractError.invalid("Closed font or invalid Unicode scalar")
        }
        if let typography {
            guard let unicode = Unicode.Scalar(scalar), let id = typography.glyphID(for: unicode),
                  UInt32(id) < resource.glyphCount else {
                throw ContractError.invalid("Pinned font has no mapped glyph")
            }
            return GlyphID(rawValue: id)
        }
        guard let face else { throw ContractError.invalid("Closed font") }
        let glyph = FT_Get_Char_Index(face, FT_ULong(scalar))
        guard glyph > 0, glyph < resource.glyphCount, glyph <= UInt32(UInt16.max) else {
            throw ContractError.invalid("Pinned font has no mapped glyph")
        }
        return GlyphID(rawValue: UInt16(glyph))
    }

    package func observe(glyph: GlyphID, pointSize: DrawingPoints) throws -> Observation {
        try checkThread()
        guard !closed, glyph.rawValue > 0, UInt32(glyph.rawValue) < resource.glyphCount,
              pointSize.value > 0, pointSize.value <= 4096 else {
            throw ContractError.invalid("Closed font, invalid glyph or point size")
        }
        if let typography {
            let outline: GlyphOutline
            do { outline = try typography.outline(glyph: glyph.rawValue) } catch {
                throw ContractError.invalid("Swift-Typography could not load the glyph outline: \(error)")
            }
            // Ink as Core Text reports it: the stored `glyf` box for TrueType, the control box otherwise.
            let ink = typography.storedBounds(glyph: glyph.rawValue) ?? outline.controlBounds
                ?? GlyphBounds(minX: 0, minY: 0, maxX: 0, maxY: 0)
            let collector = OutlineCollector(scale: pointSize.value / Double(resource.unitsPerEm))
            for element in outline.path { _ = collector.append(element) }
            collector.finish()
            guard !collector.failed else { throw ContractError.invalid("Invalid or oversized glyph outline") }
            return Observation(advance: outline.advance, inkX: ink.minX, inkY: ink.minY,
                               inkWidth: ink.maxX - ink.minX, inkHeight: ink.maxY - ink.minY, path: collector.path)
        }
        guard let face else { throw ContractError.invalid("Closed font") }
        let flags = FT_Int32(FT_LOAD_NO_SCALE | FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP)
        guard FT_Load_Glyph(face, FT_UInt(glyph.rawValue), flags) == 0,
              let slot = face.pointee.glyph, slot.pointee.format == FT_GLYPH_FORMAT_OUTLINE else {
            throw ContractError.invalid("FreeType could not load a vector glyph outline")
        }
        var outline = slot.pointee.outline
        // Ink follows CoreText: the stored `glyf` header for TrueType, the control box otherwise.
        var box = FT_BBox()
        if let storedBoxes {
            box = storedBoxes[glyph] ?? FT_BBox()
        } else {
            FT_Outline_Get_CBox(&outline, &box)
        }
        let collector = OutlineCollector(scale: pointSize.value / Double(resource.unitsPerEm))
        var functions = FT_Outline_Funcs(move_to: outlineMove, line_to: outlineLine,
                                         conic_to: outlineConic, cubic_to: outlineCubic, shift: 0, delta: 0)
        guard FT_Outline_Decompose(&outline, &functions, Unmanaged.passUnretained(collector).toOpaque()) == 0 else {
            throw ContractError.invalid("Invalid or oversized glyph outline")
        }
        collector.finish()
        guard !collector.failed else { throw ContractError.invalid("Invalid or oversized glyph outline") }
        return Observation(advance: Double(slot.pointee.advance.x), inkX: Double(box.xMin), inkY: Double(box.yMin),
                           inkWidth: Double(box.xMax - box.xMin), inkHeight: Double(box.yMax - box.yMin), path: collector.path)
    }

    package func checkThread() throws {
        guard pthread_equal(owner, pthread_self()) != 0 else { throw ContractError.invalid("Font owner used from another thread") }
    }
    private func release() {
        closed = true
        if let face { FT_Done_Face(face); self.face = nil }
        if let library { FT_Done_FreeType(library); self.library = nil }
        storage?.deallocate(); storage = nil
    }
}

/// Reads every glyph's stored bounding box from the `glyf` table, or nil for faces without one.
private func storedGlyphBoxes(_ bytes: Data) -> [GlyphID: FT_BBox]? {
    let b = [UInt8](bytes)
    func u16(_ o: Int) -> Int? { o >= 0 && o + 2 <= b.count ? Int(b[o]) << 8 | Int(b[o + 1]) : nil }
    func i16(_ o: Int) -> Int? { u16(o).map { Int(Int16(bitPattern: UInt16($0))) } }
    func u32(_ o: Int) -> Int? {
        guard let h = u16(o), let l = u16(o + 2) else { return nil }
        return h << 16 | l
    }
    guard let count = u16(4) else { return nil }
    var tables: [String: (Int, Int)] = [:]
    for i in 0..<count {
        let r = 12 + 16 * i
        guard r + 16 <= b.count, let offset = u32(r + 8), let length = u32(r + 12) else { return nil }
        tables[String(decoding: b[r..<r + 4], as: UTF8.self)] = (offset, length)
    }
    guard let glyf = tables["glyf"], let loca = tables["loca"], let head = tables["head"],
          let maxp = tables["maxp"], let glyphs = u16(maxp.0 + 4), let format = i16(head.0 + 50) else { return nil }
    func location(_ i: Int) -> Int? { format == 0 ? u16(loca.0 + 2 * i).map { $0 * 2 } : u32(loca.0 + 4 * i) }
    var boxes: [GlyphID: FT_BBox] = [:]
    for g in 0..<min(glyphs, Int(UInt16.max)) {
        guard let start = location(g), let end = location(g + 1) else { return nil }
        guard end > start else { continue }
        let o = glyf.0 + start
        guard let x0 = i16(o + 2), let y0 = i16(o + 4), let x1 = i16(o + 6), let y1 = i16(o + 8) else { return nil }
        boxes[GlyphID(rawValue: UInt16(g))] = FT_BBox(xMin: FT_Pos(x0), yMin: FT_Pos(y0), xMax: FT_Pos(x1), yMax: FT_Pos(y1))
    }
    return boxes
}

private final class OutlineCollector {
    let scale: Double
    var path: [PathElement] = []
    var current = (x: 0.0, y: 0.0)
    var open = false
    var failed = false
    init(scale: Double) { self.scale = scale }
    func append(_ operation: () throws -> PathElement) -> Int32 {
        guard path.count < 1_000_000 else { failed = true; return 1 }
        do { path.append(try operation()); return 0 } catch { failed = true; return 1 }
    }
    func point(_ x: Double, _ y: Double) throws -> MathPoint {
        MathPoint(x: try DrawingPoints(x * scale), y: try DrawingPoints(y * scale))
    }
    func finish() {
        if open {
            guard path.count < 1_000_000 else { failed = true; return }
            path.append(.close); open = false
        }
    }
}

extension OutlineCollector {
    /// Appends one Swift-Typography contour element (font units, y-up) with the same
    /// quadratic-to-cubic conversion as the FreeType callbacks below.
    func append(_ element: GlyphPathElement) -> Int32 {
        switch element {
        case .move(let p):
            finish()
            guard !failed else { return 1 }
            current = (p.x, p.y); open = true
            return append { .move(try point(p.x, p.y)) }
        case .line(let p):
            current = (p.x, p.y)
            return append { .line(try point(p.x, p.y)) }
        case .quadratic(let q, let e):
            let a = (x: current.x + (q.x - current.x) * 2 / 3, y: current.y + (q.y - current.y) * 2 / 3)
            let b = (x: e.x + (q.x - e.x) * 2 / 3, y: e.y + (q.y - e.y) * 2 / 3)
            current = (e.x, e.y)
            return append { .cubic(control1: try point(a.x, a.y), control2: try point(b.x, b.y), end: try point(e.x, e.y)) }
        case .cubic(let c1, let c2, let e):
            current = (e.x, e.y)
            return append { .cubic(control1: try point(c1.x, c1.y), control2: try point(c2.x, c2.y), end: try point(e.x, e.y)) }
        case .close:
            finish()
            return failed ? 1 : 0
        }
    }
}

private func outlineMove(_ p: UnsafePointer<FT_Vector>?, _ context: UnsafeMutableRawPointer?) -> Int32 {
    guard let p, let context else { return 1 }
    let c = Unmanaged<OutlineCollector>.fromOpaque(context).takeUnretainedValue()
    c.finish()
    guard !c.failed else { return 1 }
    c.current = (Double(p.pointee.x), Double(p.pointee.y)); c.open = true
    return c.append { .move(try c.point(c.current.x, c.current.y)) }
}
private func outlineLine(_ p: UnsafePointer<FT_Vector>?, _ context: UnsafeMutableRawPointer?) -> Int32 {
    guard let p, let context else { return 1 }
    let c = Unmanaged<OutlineCollector>.fromOpaque(context).takeUnretainedValue()
    c.current = (Double(p.pointee.x), Double(p.pointee.y))
    return c.append { .line(try c.point(c.current.x, c.current.y)) }
}
private func outlineConic(_ control: UnsafePointer<FT_Vector>?, _ end: UnsafePointer<FT_Vector>?, _ context: UnsafeMutableRawPointer?) -> Int32 {
    guard let control, let end, let context else { return 1 }
    let c = Unmanaged<OutlineCollector>.fromOpaque(context).takeUnretainedValue()
    let q = (x: Double(control.pointee.x), y: Double(control.pointee.y))
    let e = (x: Double(end.pointee.x), y: Double(end.pointee.y))
    let a = (x: c.current.x + (q.x - c.current.x) * 2 / 3, y: c.current.y + (q.y - c.current.y) * 2 / 3)
    let b = (x: e.x + (q.x - e.x) * 2 / 3, y: e.y + (q.y - e.y) * 2 / 3)
    c.current = e
    return c.append { .cubic(control1: try c.point(a.x, a.y), control2: try c.point(b.x, b.y), end: try c.point(e.x, e.y)) }
}
private func outlineCubic(_ first: UnsafePointer<FT_Vector>?, _ second: UnsafePointer<FT_Vector>?, _ end: UnsafePointer<FT_Vector>?, _ context: UnsafeMutableRawPointer?) -> Int32 {
    guard let first, let second, let end, let context else { return 1 }
    let c = Unmanaged<OutlineCollector>.fromOpaque(context).takeUnretainedValue()
    let a = (Double(first.pointee.x), Double(first.pointee.y)), b = (Double(second.pointee.x), Double(second.pointee.y))
    c.current = (Double(end.pointee.x), Double(end.pointee.y))
    return c.append { .cubic(control1: try c.point(a.0, a.1), control2: try c.point(b.0, b.1), end: try c.point(c.current.x, c.current.y)) }
}
