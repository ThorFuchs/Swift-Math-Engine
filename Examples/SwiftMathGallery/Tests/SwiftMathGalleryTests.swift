import Foundation
import XCTest
import SwiftUI
import SwiftMathUI
import SwiftMathEngine

final class SwiftMathGalleryTests: XCTestCase {
    func testCallerMacroAndPhysicalExportsForBothProfiles() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "test.half")])
        let source = #"\sqrt{\half{x}}"#
        let expression = try engine.compile(source, options: compile)
        let mathML = try engine.presentationMathML(expression)
        XCTAssertTrue(mathML.markup.contains("<mfrac"))
        XCTAssertTrue(mathML.markup.contains("<msqrt"))
        XCTAssertTrue(mathML.markup.contains(source))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 2), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("<path"))
            XCTAssertEqual(Array(outputs[1].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            XCTAssertTrue(outputs[2].data.starts(with: Array("%PDF".utf8)))
            XCTAssertGreaterThan(outputs[0].width, 0)
            XCTAssertGreaterThan(outputs[0].height, 0)
            XCTAssertFalse(outputs[0].fonts.isEmpty)
            XCTAssertEqual(outputs[0].fonts, outputs[1].fonts)
            XCTAssertEqual(outputs[0].fonts, outputs[2].fonts)
            XCTAssertEqual(outputs[0].baseline, outputs[1].baseline)
        }
        XCTAssertEqual(try engine.presentationMathML(expression).markup, mathML.markup)
    }

    func testGalleryExpressionsAndRecovery() throws {
        let engine = MathEngine()
        for source in [#"\frac{x^2+1}{y_1}"#, #"\sum_{i=1}^{n}\left(x_i+1\right)"#, #"\begin{matrix}a&b\\c&d\end{matrix}"#] {
            var options = MathCompileOptions(); options.mode = .display
            let expression = try engine.compile(source, options: options)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                XCTAssertNoThrow(try engine.pdf(expression, options: layout), "\(source) / \(profile)")
            }
        }
        XCTAssertThrowsError(try engine.compile("x^")) { error in
            guard let error = error as? MathCompilationError else { return XCTFail("Expected typed compilation diagnostics") }
            XCTAssertFalse(error.diagnostics.isEmpty)
        }
        XCTAssertNoThrow(try engine.compile("x+1"))
    }
    func testMacroNamedOperatorUsesBothPhysicalProfiles() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\N#1{\operatorname*{#1}\limits}"#, documentID: "caller.named")])
        let source = #"\frac{\N{rank}_{i}}{2}"#
        let expression = try engine.compile(source, options: options)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains(source))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .pdf, .png(pixelsPerPoint: 1)]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "application/pdf", "image/png"])
            XCTAssertFalse(rendered[0].fonts.isEmpty)
        }
    }

    func testStackedAttachmentsUseBothPhysicalProfiles() throws {
        let engine = MathEngine()
        let source = #"\def\S#1#2{\overset{#1}{#2}}\frac{\S{a}{=}}{x}"#
        let expression = try engine.compile(source)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mover"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let outputs = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertFalse(outputs[0].fonts.isEmpty)
        }
    }

    func testLabelledArrowsUseBothPhysicalProfiles() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\def\A#1{\xrightarrow{#1}}\frac{\A{x}}{2}"#)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("stretchy=\"true\""))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let outputs = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertGreaterThanOrEqual(String(decoding: outputs[0].data, as: UTF8.self).components(separatedBy: "<path").count - 1, 3)
        }
    }

    func testExtensibleArrowVariantsRenderOnSimulator() throws {
        let engine = MathEngine()
        for source in [#"\xRightarrow{f}"#, #"\xhookrightarrow[g]{\frac{x}{y}}"#,
                       #"\xleftrightharpoons{a}"#, #"\xmapsto{h}"#] {
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("stretchy=\"true\""))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let outputs = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertGreaterThanOrEqual(String(decoding: outputs[0].data, as: UTF8.self).components(separatedBy: "<path").count - 1, 2)
            }
        }
    }

    func testExtensibleArrowsDrawThroughSwiftMathUI() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\xleftrightharpoons[g]{f}"#)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let output = try engine.withLayout(expression, options: options.layout, outputs: [.pdf]) { $0[0] }
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                XCTAssertEqual(Double(image.width) / 2, output.width, accuracy: 1)
                XCTAssertEqual(Double(image.height) / 2, output.height, accuracy: 1)
                let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let pixels = UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4)
                XCTAssertGreaterThan(stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 128 }.count, 20)
            }
        }
    }

    func testNestedTextMathAndAlphabetsRenderOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\M{$\frac{x^2}{2}$}"#, documentID: "caller.text-math")])
            let source = #"\mathbf{\text{München \M}}+\mathbb{R}"#
            let expression = try engine.compile(source, options: compile)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mfrac"))
            XCTAssertTrue(markup.contains("<msup"))
            XCTAssertTrue(markup.contains(source))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                XCTAssertEqual(Double(image.width) / 2, outputs[0].width, accuracy: 1)
                XCTAssertEqual(Double(image.height) / 2, outputs[0].height, accuracy: 1)
            }
        }
    }

    func testStyledDigitsUsePinnedFacesInBothProfiles() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\mathit{012}+\mathsfit{345}+\mathfrak{6789}"#)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                let svg = String(decoding: outputs[0].data, as: UTF8.self)
                for face in ["Main-Italic", "SansSerif-Italic", "Fraktur-Regular"] { XCTAssertTrue(svg.contains("katex-0.19.0/" + face), face) }
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testTextAccentsAndUnicodeCompositionOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\E{e}"#, documentID: "caller.accent")])
            let source = #"\text{caf\'{\E} Å \ae ther $x_1$}"#
            let expression = try engine.compile(source, options: compile)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains(source.replacingOccurrences(of: "'", with: "&apos;")))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testCircledAndExtendedTextSymbolsOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\C{\textcircled{A}}"#, documentID: "caller.circle")])
            let expression = try engine.compile(#"\text{\C \'{q} \yen \checkmark}"#, options: compile)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testGroupedTextAccentsOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\B{ab}"#, documentID: "caller.grouped")])
            let source = #"\text{\textcircled{\B} \'{\textbf{ab}} \'{a{b}} \'\textbf{ab}}"#
            let expression = try engine.compile(source, options: compile)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mover"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testSansAndMonospaceTextOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\frac{\textsf{abc}}{\texttt{code}}"#)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                let svg = String(decoding: outputs[0].data, as: UTF8.self)
                XCTAssertTrue(svg.contains("katex-0.19.0/SansSerif-Regular"))
                XCTAssertTrue(svg.contains("katex-0.19.0/Typewriter-Regular"))
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testSourceColorsSurviveLightAndDarkAppearance() throws {
        try MainActor.assumeIsolated {
            func count(_ image: CGImage) -> (red: Int, dark: Int, light: Int) {
                let width = image.width, height = image.height
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 0) }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                var red = 0, dark = 0, light = 0
                for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 180 {
                    let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
                    if r > 150 && g < 80 && b < 80 { red += 1 }
                    if r < 50 && g < 50 && b < 50 { dark += 1 }
                    if r > 200 && g > 200 && b > 200 { light += 1 }
                }
                return (red, dark, light)
            }
            for source in [#"x+\textcolor{red}{y}"#, #"\left(x\color{red}y\right)+z"#] {
                let expression = try MathEngine().compile(source)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathViewOptions(); options.layout.profile = profile
                    let light = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                    light.scale = 2
                    let lightCounts = count(try XCTUnwrap(light.cgImage))
                    let dark = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .dark))
                    dark.scale = 2
                    let darkCounts = count(try XCTUnwrap(dark.cgImage))
                    XCTAssertGreaterThan(lightCounts.red, 0); XCTAssertGreaterThan(lightCounts.dark, 0)
                    XCTAssertGreaterThan(darkCounts.red, 0); XCTAssertGreaterThan(darkCounts.light, 0)
                }
            }
        }
    }

    func testGroupedAccentWithMacroMathOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\M{$x^2$}"#, documentID: "caller.accent.math")])
            let expression = try engine.compile(#"\text{\textcircled{\M}}"#, options: compile)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("caller.accent.math"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testCancellationAndStrikeoutOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source: #"\def\C#1{\xcancel{#1}}"#, documentID: "caller.cancel")])
            let expression = try engine.compile(#"\textcolor{red}{\C{\frac{x}{2}}}+\text{\sout{old $y$}}"#, options: compile)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("updiagonalstrike downdiagonalstrike"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testMacroAliasCompositionOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let source = #"\def\A#1{\frac{#1}{\sqrt{2}}}\let\B=\A\def\A#1{#1}\B{x}+\text{$\B{y}$}"#
            let expression = try engine.compile(source)
            let captured = try engine.compile(#"\let\F=\frac\def\frac#1#2{#1}\F{x}{\sqrt{2}}"#)
            XCTAssertTrue(try engine.presentationMathML(captured).markup.contains("<mfrac"))
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mfrac"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content:MathView(expression:expression, options:options))
                renderer.scale = 2; XCTAssertNotNil(renderer.cgImage)
                let capturedRenderer = ImageRenderer(content:MathView(expression:captured, options:options))
                capturedRenderer.scale = 2; XCTAssertNotNil(capturedRenderer.cgImage)
            }
        }
    }

    func testTextMathMacroCompositionOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let source = #"\def\M#1{\TextOrMath{\textbf{#1}}{\sqrt{#1}}}\text{\M{ab} $\M{x}$}+\frac{1}{2}"#
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<msqrt"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content:MathView(expression:expression, options:options))
                renderer.scale = 2; XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testRecursiveFractionMetadataAndGroupedAccentOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions()
            compile.macroSet = MathMacroSet([.init(source:#"\def\D#1{\sqrt{#1}}"#, documentID:"ios.metadata")])
            let expression = try engine.compile(#"\genfrac{\D{x}}{}{0pt}{}{a}{b}+\text{\textcircled{ab}}"#, options:compile)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("ios.metadata")); XCTAssertFalse(markup.contains("<msqrt"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content:MathView(expression:expression, options:options))
                renderer.scale = 2; XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testActuarialAngleOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\textcolor{red}{\angl{rate $x^2$}}+\frac{1}{2}"#)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("actuarial"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content:MathView(expression:expression, options:options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testPhaseAndWideArrowOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\textcolor{red}{\phase{\frac{x}{2}}}+\overrightarrow{x+y}"#)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("phasorangle"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content:MathView(expression:expression, options:options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testForegroundBoxOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let expression = try engine.compile(#"\textcolor{red}{\fbox{A $\frac{x}{2}$}}"#)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<menclose"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testMacroSubstackAndTableStretchOnSimulator() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            let source = #"\def\S{1.5}\def\arraystretch{\S}\begin{matrix}\sum_{\substack{i=1\\j=2}}x\\[2mm]y\end{matrix}"#
            let expression = try engine.compile(source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let outputs = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testStandaloneSuppressionRendersNatively() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            var compile = MathCompileOptions(); compile.mode = .display; compile.startingEquationNumber = 9
            let plain = try engine.compile(#"\frac{x}{2}+\sqrt y"#, options:compile)
            let suppressed = try engine.compile(#"\def\S{\notag}\frac{x}{2}\S+\sqrt y"#, options:compile)
            XCTAssertEqual(suppressed.nextEquationNumber, 9)
            XCTAssertFalse(try engine.presentationMathML(suppressed).markup.contains("rhoe-equation-tag"))
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let a = try engine.withLayout(plain, options:options.layout, outputs:[.svg]) { $0[0] }
                let b = try engine.withLayout(suppressed, options:options.layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(a.width, b[0].width, accuracy:0.0001); XCTAssertEqual(a.height, b[0].height, accuracy:0.0001)
                let renderer = ImageRenderer(content:MathView(expression:suppressed, options:options))
                renderer.scale = 2; XCTAssertNotNil(renderer.cgImage)
            }
        }
    }

    func testCoreSuccessorFromRetainedCompilation() throws {
        let engine = MathEngine()
        let source = #"\begin{pmatrix}\mathbf{x}&\frac{1}{2}\\\sum_{i}^{n}&\text{mass $y$}\end{pmatrix}"#
        let expression = try engine.compile(source)
        let core = try engine.mathMLCore(expression)
        XCTAssertTrue(core.markup.contains("<mtable")); XCTAssertTrue(core.markup.contains("<mtext"))
        XCTAssertTrue(core.markup.contains("𝐱")); XCTAssertTrue(core.markup.contains("<mfrac"))
        XCTAssertTrue(core.stylesheet.isEmpty)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mtable"))
    }

    func testWidthAwareEquationRendersNatively() throws {
        try MainActor.assumeIsolated {
            let engine = MathEngine()
            for side in [MathEquationTagSide.left, .right] {
                var compile = MathCompileOptions(); compile.mode = .display; compile.equationTagSide = side
                let expression = try engine.compile(#"\begin{equation}\frac{x}{2}\tag{Q}\end{equation}"#, options: compile)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathViewOptions(); options.layout.profile = profile
                    options.layout.availableWidth = 300; options.layout.padding = 2
                    let exports = try engine.withLayout(expression, options: options.layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                    XCTAssertEqual(exports[0].width, 304, accuracy: 0.001)
                    let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                    renderer.scale = 2
                    XCTAssertNotNil(renderer.cgImage)
                }
            }
        }
    }

    func testStandaloneLeftTagRendersNatively() throws {
        try MainActor.assumeIsolated {
            var compile = MathCompileOptions(); compile.mode = .display; compile.equationTagSide = .left
            compile.macroSet = MathMacroSet([.init(source: #"\def\T{\tag*{A}}"#, documentID: "caller.tag")])
            let expression = try MathEngine().compile(#"\frac{x}{2}+\sqrt y\T"#, options: compile)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
                let context = try XCTUnwrap(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                XCTAssertGreaterThan(stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 128 }.count, 20)
            }
        }
    }

    func testNumberedDisplayAndTagsRenderNatively() throws {
        try MainActor.assumeIsolated {
            var compile = MathCompileOptions(); compile.mode = .display; compile.startingEquationNumber = 7
            compile.macroSet = MathMacroSet([.init(source: #"\def\T{\tag{A}}"#, documentID: "caller.tag")])
            let expression = try MathEngine().compile(#"\begin{align}x&=\frac12\\y&=\sqrt2\T\end{align}"#, options: compile)
            XCTAssertEqual(expression.nextEquationNumber, 8)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                XCTAssertGreaterThan(image.width, 0); XCTAssertGreaterThan(image.height, 0)
                var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
                let context = try XCTUnwrap(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                XCTAssertGreaterThan(stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 128 }.count, 20)
            }
        }
    }

    func testMacroDisplayAlignmentRendersNatively() throws {
        try MainActor.assumeIsolated {
            var compile = MathCompileOptions(); compile.mode = .display
            compile.macroSet = MathMacroSet([.init(source: #"\def\E{align*}"#, documentID: "caller.environment")])
            let expression = try MathEngine().compile(#"\begin{\E}\frac{x}{2}&=\sqrt{y}\\a&=b\end{\E}"#, options: compile)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                let renderer = ImageRenderer(content: MathView(expression: expression, options: options))
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                XCTAssertGreaterThan(image.width, 0); XCTAssertGreaterThan(image.height, 0)
            }
        }
    }

    func testComposedTablesRenderNatively() throws {
        try MainActor.assumeIsolated {
            for source in [#"\begin{pmatrix*}[r]\frac{x}{2}&y\\a&\sqrt{b}\end{pmatrix*}"#,
                           #"\textcolor{red}{\begin{array}{|l:r|}\hline a&b\\[2pt]\hdashline c&d\\\hline\end{array}}"#,
                           #"\begin{aligned}x&-y\\a&=b\end{aligned}"#] {
                let expression = try MathEngine().compile(source)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathViewOptions(); options.layout.profile = profile
                    let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                    renderer.scale = 2
                    let image = try XCTUnwrap(renderer.cgImage)
                    XCTAssertGreaterThan(image.width, 0); XCTAssertGreaterThan(image.height, 0)
                    var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
                    let context = try XCTUnwrap(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                    let opaque = stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 128 }.count
                    XCTAssertGreaterThan(opaque, 20)
                    if source.contains("textcolor") {
                        let red = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0] > 150 && pixels[$0 + 1] < 80 && pixels[$0 + 2] < 80 && pixels[$0 + 3] > 180 }.count
                        XCTAssertGreaterThan(red, 0)
                    }
                }
            }
        }
    }

    func testDisplayAndRightCasesRenderNatively() throws {
        try MainActor.assumeIsolated {
            for environment in ["dcases", "rcases", "drcases"] {
                let source = "\\begin{" + environment + #"}\frac{x}{2}&\sqrt{y}\end{"# + environment + "}"
                let expression = try MathEngine().compile(source)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathViewOptions(); options.layout.profile = profile
                    let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, .light))
                    renderer.scale = 2
                    let image = try XCTUnwrap(renderer.cgImage)
                    XCTAssertGreaterThan(image.width, 0); XCTAssertGreaterThan(image.height, 0)
                }
            }
        }
    }

    func testColorBoxesRemainVisibleInBothAppearances() throws {
        try MainActor.assumeIsolated {
            let expression = try MathEngine().compile(#"\colorbox{yellow}{A}+\fcolorbox{red}{#00ff00}{B}"#)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathViewOptions(); options.layout.profile = profile
                for scheme in [ColorScheme.light, .dark] {
                    let renderer = ImageRenderer(content: MathView(expression: expression, options: options).environment(\.colorScheme, scheme))
                    renderer.scale = 2
                    let image = try XCTUnwrap(renderer.cgImage), width = image.width, height = image.height
                    var pixels = [UInt8](repeating: 0, count: width * height * 4)
                    let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                    var yellow = 0, green = 0, red = 0
                    for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 180 {
                        let r = pixels[i], g = pixels[i + 1], b = pixels[i + 2]
                        if r > 180 && g > 180 && b < 80 { yellow += 1 }
                        if r < 80 && g > 180 && b < 80 { green += 1 }
                        if r > 180 && g < 80 && b < 80 { red += 1 }
                    }
                    XCTAssertGreaterThan(yellow, 0); XCTAssertGreaterThan(green, 0); XCTAssertGreaterThan(red, 0)
                }
            }
        }
    }

}
