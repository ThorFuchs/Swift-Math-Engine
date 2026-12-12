import Foundation
import SwiftMathModel

/// Portable serialization of an existing display list and already resolved glyph outlines.
/// Font loading and native handles remain the caller's responsibility.
package enum SVGRenderer {
    package static let revision = "SM06.1.SVG.display-list.v1"
    package struct Viewport {
        package let width: Double, height: Double, baselineX: Double, baselineY: Double, scale: Double
        package init(width: Double, height: Double, baselineX: Double, baselineY: Double, scale: Double = 1) {
            self.width = width; self.height = height; self.baselineX = baselineX; self.baselineY = baselineY; self.scale = scale
        }
    }
    package struct Color {
        package let red: Double, green: Double, blue: Double, alpha: Double
        package init(red: Double, green: Double, blue: Double, alpha: Double) {
            self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
        }
        fileprivate var valid: Bool { [red, green, blue, alpha].allSatisfy { $0.isFinite && (0...1).contains($0) } }
        fileprivate var rgb: String { "rgb(\(number(red * 100))%,\(number(green * 100))%,\(number(blue * 100))%)" }
    }

    /// Empty outlines are allowed only when the verified provider identifies an inkless glyph.
    package static func render(_ list: DisplayList, viewport: Viewport, foreground: Color, background: Color,
                               outline: (FontResource, DrawingPoints, GlyphID) throws -> [PathElement]) throws -> Data {
        guard [viewport.width, viewport.height, viewport.baselineX, viewport.baselineY, viewport.scale].allSatisfy(\.isFinite),
              viewport.width > 0, viewport.height > 0, viewport.scale > 0, foreground.valid, background.valid else {
            throw ContractError.invalid("Invalid SVG viewport or color")
        }
        var output = "", bytes = 0, pathElements = 0, clipID = 0
        let maximumBytes = 16_777_216
        func append(_ value: String) throws {
            let count = value.utf8.count
            guard count <= maximumBytes - bytes else { throw ContractError.limitExceeded("SVG output bytes") }
            bytes += count; output.append(value)
        }
        func rect(_ value: MathRect) -> String {
            "x=\"\(number(value.origin.x.value))\" y=\"\(number(value.origin.y.value))\" width=\"\(number(value.width.value))\" height=\"\(number(value.height.value))\""
        }
        func path(_ elements: [PathElement]) throws -> String {
            guard elements.count <= list.budgets.drawOperations - pathElements else { throw ContractError.limitExceeded("SVG outline elements") }
            pathElements += elements.count
            var commands: [String] = []; commands.reserveCapacity(elements.count)
            var started = false
            for element in elements {
                switch element {
                case .move(let p): started = true; commands.append("M\(number(p.x.value)) \(number(p.y.value))")
                case .line(let p):
                    guard started else { throw ContractError.invalid("SVG path lacks a move") }
                    commands.append("L\(number(p.x.value)) \(number(p.y.value))")
                case .cubic(let c1, let c2, let end):
                    guard started else { throw ContractError.invalid("SVG path lacks a move") }
                    commands.append("C\(number(c1.x.value)) \(number(c1.y.value)) \(number(c2.x.value)) \(number(c2.y.value)) \(number(end.x.value)) \(number(end.y.value))")
                case .close:
                    guard started else { throw ContractError.invalid("SVG path lacks a move") }
                    commands.append("Z")
                }
            }
            return commands.joined(separator: " ")
        }
        try append("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(number(viewport.width))\" height=\"\(number(viewport.height))\" viewBox=\"0 0 \(number(viewport.width)) \(number(viewport.height))\" data-baseline-x=\"\(number(viewport.baselineX))\" data-baseline-y=\"\(number(viewport.baselineY))\">")
        if background.alpha > 0 { try append("<rect x=\"0\" y=\"0\" width=\"\(number(viewport.width))\" height=\"\(number(viewport.height))\" fill=\"\(background.rgb)\" fill-opacity=\"\(number(background.alpha))\"/>") }
        try append("<g transform=\"matrix(\(number(viewport.scale)) 0 0 \(number(-viewport.scale)) \(number(viewport.baselineX)) \(number(viewport.baselineY)))\" fill=\"\(foreground.rgb)\" fill-opacity=\"\(number(foreground.alpha))\" fill-rule=\"nonzero\">")
        var groups = [0]
        for operation in list.operations {
            switch operation {
            case .pushState:
                try append("<g>"); groups.append(1)
            case .popState:
                guard groups.count > 1, let count = groups.popLast() else { throw ContractError.invalid("Unbalanced SVG state") }
                for _ in 0..<count { try append("</g>") }
            case .setFillColor(let color):
                let rgb = "rgb(\(number(Double(color.red) / 255 * 100))%,\(number(Double(color.green) / 255 * 100))%,\(number(Double(color.blue) / 255 * 100))%)"
                try append("<g fill=\"\(rgb)\" fill-opacity=\"\(number(Double(color.alpha) / 255))\">")
                groups[groups.count - 1] += 1
            case .transform(let t):
                try append("<g transform=\"matrix(\(number(t.a)) \(number(t.b)) \(number(t.c)) \(number(t.d)) \(number(t.translation.x.value)) \(number(t.translation.y.value)))\">")
                groups[groups.count - 1] += 1
            case .clip(let value):
                let id = "clip\(clipID)"; clipID += 1
                try append("<defs><clipPath id=\"\(id)\" clipPathUnits=\"userSpaceOnUse\"><rect \(rect(value))/></clipPath></defs><g clip-path=\"url(#\(id))\">")
                groups[groups.count - 1] += 1
            case .fillRule(let value, _): try append("<rect \(rect(value))/>")
            case .fillPath(let elements, _): try append("<path d=\"\(try path(elements))\"/>")
            case .glyphs(let run):
                guard let resource = list.resources.fonts.first(where: { $0.id == run.font }) else { throw ContractError.invalid("Unknown SVG font") }
                let fontID = try escape(resource.id.rawValue)
                for glyph in run.glyphs {
                    let elements = try outline(resource, run.pointSize, glyph.glyph)
                    guard !elements.isEmpty else { continue }
                    try append("<path data-font-id=\"\(fontID)\" data-font-sha256=\"\(resource.binarySHA256.hex)\" data-glyph=\"\(glyph.glyph.rawValue)\" transform=\"translate(\(number(glyph.position.x.value)) \(number(glyph.position.y.value)))\" d=\"\(try path(elements))\"/>")
                }
            }
        }
        guard groups.count == 1 else { throw ContractError.invalid("Unbalanced SVG state") }
        for _ in 0..<groups[0] { try append("</g>") }
        try append("</g></svg>")
        return Data(output.utf8)
    }
    private static func number(_ value: Double) -> String { value == 0 ? "0" : String(value) }
    private static func escape(_ value: String) throws -> String {
        guard value.unicodeScalars.allSatisfy({ $0.value == 9 || $0.value == 10 || $0.value == 13 || ($0.value >= 32 && $0.value != 0xfffe && $0.value != 0xffff) }) else {
            throw ContractError.invalid("Invalid SVG identifier")
        }
        return value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
}
