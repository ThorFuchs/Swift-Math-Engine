// Runtime qualification of the parts that the coverage probes do not reach:
// PNG, SVG and PDF encoding and the SwiftUI views, on every backend. Built on
// the current Xcode and run on the floor systems (macOS 15, iOS 18 Simulator),
// see Tools/Qualification/README.md. Prints one line per check and exits with 1
// if any check fails.
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import SwiftMathNative
import SwiftMathSwiftUI

var failures = 0
@MainActor func check(_ name: String, _ body: () throws -> String) {
    do { print("ok    \(name): \(try body())") } catch {
        failures += 1; print("FAIL  \(name): \(error)")
    }
}
struct Failed: Error, CustomStringConvertible { let description: String }
func expect(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition { throw Failed(description: message()) }
}

/// Pixels whose alpha is above half, in an RGBA copy of the image.
func inkedPixels(_ image: CGImage) throws -> Int {
    let width = image.width, height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
    }
    try expect(drawn, "no bitmap context")
    return stride(from: 3, to: bytes.count, by: 4).reduce(0) { $0 + (bytes[$1] > 127 ? 1 : 0) }
}

let system = ProcessInfo.processInfo.operatingSystemVersionString
print("system: \(system)")
let formula = #"\int_0^1 \frac{x^2}{\sqrt{1+x}}\,dx + \left(\sum_{k=1}^n \binom{n}{k}\right) \text{ for } \mathbb{R}"#
let engine = FormulaRenderer(textFallback: .disabled)
let backends: [MathFont] = [.kaTeXFonts, .stixTwo, .ibmPlex]

for backend in backends {
    check("png \(backend.rawValue)") {
        let result = try engine.render(.init(tex: formula, mode: .display, output: .png(backend, pixelsPerPoint: 2)))
        guard let source = CGImageSourceCreateWithData(result.data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failed(description: "not a PNG") }
        guard let viewport = result.viewport else { throw Failed(description: "no viewport") }
        try expect(image.width == viewport.pixelWidth && image.height == viewport.pixelHeight,
                   "image \(image.width)×\(image.height), viewport \(String(describing: viewport.pixelWidth))×\(String(describing: viewport.pixelHeight))")
        let ink = try inkedPixels(image)
        try expect(ink > 1000, "only \(ink) inked pixels")
        return "\(image.width)×\(image.height), \(ink) inked pixels"
    }
    check("svg \(backend.rawValue)") {
        let result = try engine.render(.init(tex: formula, mode: .display, output: .svg(backend)))
        let text = String(decoding: result.data, as: UTF8.self)
        try expect(text.contains("<svg") && text.contains("<path"), "no SVG paths")
        return "\(result.data.count) bytes"
    }
    check("pdf \(backend.rawValue)") {
        let result = try engine.render(.init(tex: formula, mode: .display, output: .pdf(backend)))
        guard let provider = CGDataProvider(data: result.data as CFData), let document = CGPDFDocument(provider) else {
            throw Failed(description: "not a PDF")
        }
        try expect(document.numberOfPages == 1, "\(document.numberOfPages) pages")
        return "\(result.data.count) bytes"
    }
}

MainActor.assumeIsolated {
    for backend in backends {
        check("MathView \(backend.rawValue)") {
            let view = MathView(formula, mode: .display, font: backend)
            if let failure = view.renderingFailure { throw Failed(description: "\(failure.stage): \(failure.message)") }
            let renderer = ImageRenderer(content: view.padding(4).background(Color.white))
            renderer.scale = 2
            guard let image = renderer.cgImage else { throw Failed(description: "ImageRenderer drew nothing") }
            // On white, ink is any pixel that is not white.
            let width = image.width, height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            let ink = stride(from: 0, to: bytes.count, by: 4).reduce(0) { $0 + (bytes[$1] < 128 ? 1 : 0) }
            try expect(ink > 1000, "only \(ink) dark pixels")
            return "\(width)×\(height), \(ink) dark pixels"
        }
    }
    check("MathView reports a failure") {
        let failure = MathView(#"\frac{a"#).renderingFailure
        try expect(failure?.stage == .source, "stage \(String(describing: failure?.stage))")
        return "stage source"
    }
}

print(failures == 0 ? "runtime qualification passed" : "runtime qualification: \(failures) checks failed")
exit(failures == 0 ? 0 : 1)
