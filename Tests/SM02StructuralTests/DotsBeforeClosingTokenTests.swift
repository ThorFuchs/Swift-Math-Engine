import Foundation
import XCTest
import SwiftMathML

/// KaTeX 0.19.1 expands `\cdots` to `\@cdots\,` when a closing delimiter or
/// punctuation follows (`spaceAfterDots` in src/macros.ts), and `\dotsb`,
/// `\dotsm` and `\dotsi` go through `\cdots`. These inputs were rejected before.
final class DotsBeforeClosingTokenTests: XCTestCase {
    private let commands = [#"\cdots"#, #"\dotsb"#, #"\dotsm"#, #"\dotsi"#]
    private let closers = [")", "]", #"\rbrack"#, #"\}"#, #"\rbrace"#, #"\rangle"#, #"\rceil"#, #"\rfloor"#,
                           #"\rgroup"#, #"\rmoustache"#, ";", ".", ","]

    /// The markup without the TeX annotation, which repeats the source.
    private func markup(_ tex: String, mode: MathMode = .inline) throws -> String {
        let markup = try MathMLEngine().render(tex, mode: mode).markup
        return markup.replacingOccurrences(of: #"<annotation encoding="application/x-tex">[^<]*</annotation>"#,
                                           with: "", options: .regularExpression)
    }

    func testDotsBeforeAClosingTokenAddAThinSpace() throws {
        for command in commands {
            for closer in closers {
                for mode in [MathMode.inline, .display] {
                    let tex = "x" + command + closer
                    XCTAssertEqual(try markup(tex, mode: mode), try markup("x" + command + #"\,"# + closer, mode: mode),
                                   "\(tex) in \(mode)")
                }
            }
        }
    }

    func testDotsBeforeRightDelimitersAndBigClosers() throws {
        for command in commands {
            XCTAssertEqual(try markup(#"\left("# + command + #"\right)"#), try markup(#"\left("# + command + #"\,\right)"#))
            XCTAssertEqual(try markup(#"\bigl("# + command + #"\bigr)"#), try markup(#"\bigl("# + command + #"\,\bigr)"#))
        }
    }

    func testDotsBeforeOtherTokensAddNoSpace() throws {
        for command in commands {
            for next in [" x", "+", "=", #"\alpha"#, "("] {
                XCTAssertNoThrow(try markup(command + next))
                XCTAssertNotEqual(try markup(command + next), try markup(command + #"\,"# + next), command + next)
            }
            XCTAssertNoThrow(try markup(command))
        }
    }

    func testEverydaySequences() throws {
        for tex in [#"a_1,\cdots,a_n"#, #"(x_1,\cdots,x_n)"#, #"\{1,2,\cdots\}"#, #"1+2+\cdots."#,
                    #"\left(a_1+\cdots+a_n\right)"#, #"x_1\dotsb x_n;"#] {
            XCTAssertNoThrow(try MathMLEngine().render(tex), tex)
        }
    }
}
