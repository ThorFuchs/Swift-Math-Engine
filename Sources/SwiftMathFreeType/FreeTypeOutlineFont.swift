import Foundation
import CFreeType
import SwiftMathModel
import SwiftMathDigest
#if os(Linux)
import Glibc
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
    private let resource: FontResource

    package init(bytes: Data, resource: FontResource) throws {
        guard !bytes.isEmpty, bytes.count <= 64 * 1024 * 1024, resource.faceIndex == 0,
              resource.variations.isEmpty, resource.features.isEmpty,
              Digest.hex(Digest.sha256(bytes)) == resource.binarySHA256.hex else {
            throw ContractError.invalid("FreeType font bytes or configuration do not match the admitted resource")
        }
        self.resource = resource
        let copy = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count)
        bytes.copyBytes(to: copy, count: bytes.count)
        storage = copy
        guard FT_Init_FreeType(&library) == 0, let library,
              FT_New_Memory_Face(library, copy, FT_Long(bytes.count), 0, &face) == 0,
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
        guard let face, scalar <= 0x10ffff, !(0xd800...0xdfff).contains(scalar) else {
            throw ContractError.invalid("Closed font or invalid Unicode scalar")
        }
        let glyph = FT_Get_Char_Index(face, FT_ULong(scalar))
        guard glyph > 0, glyph < resource.glyphCount, glyph <= UInt32(UInt16.max) else {
            throw ContractError.invalid("Pinned font has no mapped glyph")
        }
        return GlyphID(rawValue: UInt16(glyph))
    }

    package func observe(glyph: GlyphID, pointSize: DrawingPoints) throws -> Observation {
        try checkThread()
        guard let face, glyph.rawValue > 0, UInt32(glyph.rawValue) < resource.glyphCount,
              pointSize.value > 0, pointSize.value <= 4096 else {
            throw ContractError.invalid("Closed font, invalid glyph or point size")
        }
        let flags = FT_Int32(FT_LOAD_NO_SCALE | FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP)
        guard FT_Load_Glyph(face, FT_UInt(glyph.rawValue), flags) == 0,
              let slot = face.pointee.glyph, slot.pointee.format == FT_GLYPH_FORMAT_OUTLINE else {
            throw ContractError.invalid("FreeType could not load a vector glyph outline")
        }
        var outline = slot.pointee.outline
        var box = FT_BBox()
        guard FT_Outline_Get_BBox(&outline, &box) == 0 else { throw ContractError.invalid("Invalid glyph bounds") }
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
        if let face { FT_Done_Face(face); self.face = nil }
        if let library { FT_Done_FreeType(library); self.library = nil }
        storage?.deallocate(); storage = nil
    }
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
