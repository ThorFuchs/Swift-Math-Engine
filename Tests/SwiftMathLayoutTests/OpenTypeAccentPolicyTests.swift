import Testing
import SwiftMathModel
import SwiftMathFontData
@testable import SwiftMathLayout

struct OpenTypeAccentPolicyTests {
    @Test func finiteKindsStayInsideActualESelectionAndSegmentsNeverBecomeScalars() throws {
        let kinds: [DecorationKind] = [.grave,.acute,.hat,.tilde,.bar,.breve,.dot,.ddot,.mathring,.check,.vec,
            .widehat,.widecheck,.widetilde,.utilde]
        let selected = try Set(kinds.map { try OpenTypeAccentPolicy.scalar(for:$0) })
        #expect(selected == OpenTypeStructuralContract.accentScalars)
        #expect(OpenTypeAccentPolicy.stretches(.widehat) && !OpenTypeAccentPolicy.stretches(.vec))
        for kind in [DecorationKind.overlinesegment,.underlinesegment,.overbrace,.overrightarrow,.overline] {
            #expect(throws:(any Error).self) { try OpenTypeAccentPolicy.scalar(for:kind) }
        }
    }

    @Test func actualAttachmentAbsencePresentZeroAndSignedValuesRemainDistinct() throws {
        #expect(try OpenTypeAccentPolicy.attachment(advance:.init(600),explicit:nil).value == 300)
        #expect(try OpenTypeAccentPolicy.attachment(advance:.init(600),explicit:.zero).value == 0)
        #expect(try OpenTypeAccentPolicy.attachment(advance:.zero,explicit:.init(-230)).value == -230)
        #expect(throws:(any Error).self) { try OpenTypeAccentPolicy.attachment(advance:.init(-1),explicit:nil) }
    }

    @Test func baselineUsesNativeHeightOrUnderGapWithoutRecenteringRawMetrics() throws {
        #expect(try OpenTypeAccentPolicy.baseline(placement:.above,bodyTop:7,bodyBottom:-3,accentTop:10,accentBaseHeight:10,underGap:2) == 0)
        #expect(try OpenTypeAccentPolicy.baseline(placement:.above,bodyTop:15,bodyBottom:-3,accentTop:10,accentBaseHeight:10,underGap:2) == 5)
        #expect(try OpenTypeAccentPolicy.baseline(placement:.below,bodyTop:7,bodyBottom:-3,accentTop:10,accentBaseHeight:10,underGap:2) == -15)
        #expect(throws:(any Error).self) {
            try OpenTypeAccentPolicy.baseline(placement:.above,bodyTop:Double.infinity,bodyBottom:0,accentTop:1,accentBaseHeight:10,underGap:2)
        }
    }
}
