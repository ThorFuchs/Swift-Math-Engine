import XCTest
import SwiftMathEngine

final class TextAlphabetProductTests: XCTestCase {
    func testPinnedTextOwnersAndMathAlphabetsCompileAndCompose() throws {
        let engine = MathEngine()
        let textCommands = ["text", "textrm", "textsf", "texttt", "textnormal", "textbf", "textmd", "textit", "textup", "emph"]
        for command in textCommands {
            let source = "\\" + command + "{abc}z"
            let compiled = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(compiled).markup.contains(source), source)
        }
        let fonts = ["mathrm", "mathit", "mathbf", "mathnormal", "mathsfit", "mathbb", "mathcal", "mathfrak", "mathscr", "mathsf", "mathtt", "boldsymbol", "Bbb", "bold", "frak", "bm"]
        for command in fonts {
            let source = "\\" + command + "{A}_i"
            let compiled = try engine.compile(source)
            let output = try engine.presentationMathML(compiled)
            XCTAssertTrue(output.markup.contains("<msub"), source)
            XCTAssertTrue(output.markup.contains(source), source)
        }
    }

    func testTextPunctuationAndUnicodeRenderFromRetainedCompilation() throws {
        let engine = MathEngine()
        let source = #"\text{München\space 50\%}"#
        let expression = try engine.compile(source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("München"))
        XCTAssertTrue(markup.contains("%"))
        #if os(macOS) || os(Linux)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            #if os(Linux)
            if profile == .openTypeMath {
                XCTAssertThrowsError(try engine.withLayout(expression, options: layout, outputs: [.svg]) { $0 }) { error in
                    XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
                }
                continue
            }
            #endif
            let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: rendered[0].data, as: UTF8.self).contains("<path"))
            XCTAssertFalse(rendered[0].fonts.isEmpty)
        }
        #endif
    }
    func testNestedMathInTextRendersInAvailableProfiles() throws {
        let engine = MathEngine()
        let source = #"\text{mass $\frac{x^2}{2}$ kg}"#
        let expression = try engine.compile(source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("<mfrac"))
        XCTAssertTrue(markup.contains("<msup"))
        #if os(macOS) || os(Linux)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            #if os(Linux)
            if profile == .openTypeMath {
                XCTAssertThrowsError(try engine.withLayout(expression, options: layout, outputs: [.svg]) { $0 }) { error in
                    XCTAssertEqual((error as? MathOutputError)?.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
                }
                continue
            }
            #endif
            let outputs = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("<path"))
        }
        #endif
    }

    func testMathematicalAlphabetsRenderInBothProfiles() throws {
        let engine = MathEngine()
        let fonts = ["mathrm", "mathit", "mathbf", "mathnormal", "mathsfit", "mathbb", "mathcal", "mathfrak", "mathscr", "mathsf", "mathtt", "boldsymbol", "Bbb", "bold", "frak", "bm"]
        #if os(macOS) || os(Linux)
        for font in fonts {
            let expression = try engine.compile("\\" + font + "{A}_i")
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                do {
                    let rendered = try engine.withLayout(expression, options: options, outputs: [.svg]) { $0[0] }
                    XCTAssertTrue(String(decoding: rendered.data, as: UTF8.self).contains("<path"), font)
                    XCTAssertFalse(rendered.fonts.isEmpty, font)
                } catch { XCTFail("\(font) / \(profile): \(error)") }
            }
        }
        #endif
    }

    func testNamedTextSymbolsRenderInAvailableProfiles() throws {
        let engine = MathEngine()
        let names = ["textdollar", "textunderscore", "textbraceleft", "textbraceright", "textless", "textgreater", "textbar", "textasciitilde", "textbackslash", "textasciicircum", "lbrack", "rbrack"]
        #if os(macOS) || os(Linux)
        for name in names {
            let expression = try engine.compile("\\text{a\\" + name + " b}")
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                #if os(Linux)
                if profile == .openTypeMath { continue }
                #endif
                var options = MathLayoutOptions(); options.profile = profile
                do {
                    let rendered = try engine.withLayout(expression, options: options, outputs: [.svg]) { $0[0] }
                    XCTAssertTrue(String(decoding: rendered.data, as: UTF8.self).contains("<path"), name)
                    XCTAssertFalse(rendered.fonts.isEmpty, name)
                } catch { XCTFail("\(name) / \(profile): \(error)") }
            }
        }
        #endif
    }

    func testTextStylesAndNestedMacrosUseExistingKaTeXFonts() throws {
        let engine = MathEngine()
        let names = ["text", "textrm", "textsf", "texttt", "textnormal", "textbf", "textmd", "textit", "textup", "emph"]
        #if os(macOS) || os(Linux)
        for name in names {
            let expression = try engine.compile("\\" + name + "{abc}")
            var options = MathLayoutOptions(); options.profile = .kaTeXCompatible
            do {
                let output = try engine.withLayout(expression, options: options, outputs: [.svg]) { $0[0] }
                XCTAssertTrue(String(decoding: output.data, as: UTF8.self).contains("<path"), name)
            } catch { XCTFail("\(name): \(error)") }
        }
        let nested = try engine.compile(#"\def\S#1{\textbf{#1}}\frac{\S{bold}}{\sqrt{x}}"#)
        var options = MathLayoutOptions(); options.profile = .kaTeXCompatible
        XCTAssertFalse(try engine.svg(nested, options: options).isEmpty)
        #endif
    }

    func testTextInheritsEnclosingMathematicalFont() throws {
        let engine = MathEngine()
        let cases = [(#"\mathbf{\text{abc}}"#, #"\textbf{abc}"#),
                     (#"\mathit{\text{abc}}"#, #"\textit{abc}"#),
                     (#"\mathrm{\text{abc}}"#, #"\textrm{abc}"#)]
        #if os(macOS) || os(Linux)
        for (inherited, explicit) in cases {
            let first = try engine.compile(inherited), second = try engine.compile(explicit)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                #if os(Linux)
                if profile == .openTypeMath { continue }
                #endif
                var options = MathLayoutOptions(); options.profile = profile
                let a = try engine.withLayout(first, options: options, outputs: [.svg]) { $0[0] }
                let b = try engine.withLayout(second, options: options, outputs: [.svg]) { $0[0] }
                XCTAssertEqual(a.width, b.width, accuracy: 0.00001, "Inherited font differs from explicit equivalent: \(inherited) / \(profile)")
            }
        }
        #endif
    }

    func testSansAndMonospaceMathFontsCarryIntoKaTeXText() throws {
        let engine = MathEngine()
        let cases = [(#"\mathsf{\text{abc}}"#, #"\textsf{abc}"#),
                     (#"\mathtt{\text{abc}}"#, #"\texttt{abc}"#),
                     (#"\mathsfit{\text{abc}}"#, #"\textsf{\textit{abc}}"#)]
        #if os(macOS) || os(Linux)
        for (inherited, explicit) in cases {
            let first = try engine.compile(inherited), second = try engine.compile(explicit)
            var options = MathLayoutOptions(); options.profile = .kaTeXCompatible
            let a = try engine.withLayout(first, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(second, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(a.width, b.width, accuracy: 0.00001, inherited)
        }
        #endif
    }

    func testAlphabetFamiliesComposeUpperLowerDigitsAndScripts() throws {
        let engine = MathEngine()
        let fonts = ["mathrm", "mathit", "mathbf", "mathnormal", "mathsfit", "mathbb", "mathcal", "mathfrak", "mathscr", "mathsf", "mathtt", "boldsymbol", "Bbb", "bold", "frak", "bm"]
        #if os(macOS) || os(Linux)
        for font in fonts {
            let source = "\\" + font + "{ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789}_i"
            do {
                let expression = try engine.compile(source)
                XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<msub"), font)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var options = MathLayoutOptions(); options.profile = profile
                    let lacksStyledDigits = ["mathit", "mathsfit", "mathfrak", "frak"].contains(font)
                    if profile == .openTypeMath && lacksStyledDigits {
                        XCTAssertThrowsError(try engine.svg(expression, options: options), "A missing selected OpenType digit representation must not be substituted") { error in
                            XCTAssertTrue((error as? MathOutputError)?.message.contains("unsupportedFeature") == true, "\(font): \(error)")
                        }
                    } else {
                        XCTAssertFalse(try engine.svg(expression, options: options).isEmpty, "\(font) / \(profile)")
                    }
                }
            } catch { XCTFail("\(font): \(error)") }
        }
        #endif
    }

    func testCorePolicyExplicitlyRejectsNestedTextMath() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\text{mass $x^2$}"#)
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            guard let error = error as? MathOutputError else { return XCTFail("Expected typed output refusal") }
            XCTAssertEqual(error.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
        }
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<msup"))
    }

}
