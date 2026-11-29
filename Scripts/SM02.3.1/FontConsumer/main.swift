import Foundation
import RhoeMathModel
import RhoeMathFontData
import RhoeMathKaTeXResources
import RhoeMathOpenTypeResources

enum Failure: Error { case missing, mismatch, changedAccepted }
guard let fontURL = KaTeXFontAssets.fontURL(fileName:"KaTeX_Main-Regular.ttf") else { throw Failure.missing }
let katex = try Data(contentsOf:fontURL)
let sfnt = try SFNTIdentity(bytes:Array(katex))
guard katex.count == 53_580, sfnt.unitsPerEm == 1000, sfnt.glyphCount == 286,
      KaTeXFontAssets.fontURL(fileName:"../KaTeX_Main-Regular.ttf") == nil else { throw Failure.mismatch }
let identity = try OpenTypeMathResourceIdentity.stixO1()
let original = try OpenTypeMathResources.stixData()
let font = try OpenTypeFontData(bytes:Array(original),resource:identity.font,mathSHA256:identity.mathSHA256)
let glyph = try font.glyph(for:0x1d434)
guard original.count == 838_652, glyph.rawValue == 3300, try font.advance(of:glyph).value == 681 else { throw Failure.mismatch }
var changed = Array(original); changed[changed.count-1] ^= 1
var rejected = false
do { _ = try OpenTypeFontData(bytes:changed,resource:identity.font,mathSHA256:identity.mathSHA256) } catch { rejected = true }
guard rejected else { throw Failure.changedAccepted }
print("font-bundle=katex-and-stix-verified sfnt=verified")
print("font-decoder=verified glyph=3300 advance=681 changed-font=refused")
