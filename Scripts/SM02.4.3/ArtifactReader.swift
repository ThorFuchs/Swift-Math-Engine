import Foundation
import CoreGraphics
import ImageIO
import PDFKit
import CryptoKit

struct Bounds: Encodable { let x,y,width,height: Double }
struct Observation: Encodable {
 let filename,format,rawSHA256,pixelSHA256: String
 let byteCount,pixelWidth,pixelHeight,nontransparentPixels: Int
 let inkBoundsPixels: [Int]
 let pdfPageCount: Int?
 let mediaBox,cropBox: Bounds?
}
func hash(_ data:Data)->String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
func bitmap(_ width:Int,_ height:Int,draw:(CGContext)->Void) throws -> (String,Int,[Int]) {
 guard width>0,height>0,width<=8192,height<=8192,let space=CGColorSpace(name:CGColorSpace.sRGB) else { throw NSError(domain:"Reader",code:1) }
 var pixels=[UInt8](repeating:0,count:width*height*4)
 try pixels.withUnsafeMutableBytes { raw in
  guard let context=CGContext(data:raw.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { throw NSError(domain:"Reader",code:2) }
  draw(context)
 }
 var n=0,minX=width,minY=height,maxX = -1,maxY = -1
 for y in 0..<height { for x in 0..<width { if pixels[(y*width+x)*4+3] != 0 {n+=1;minX=min(minX,x);minY=min(minY,y);maxX=max(maxX,x);maxY=max(maxY,y)} } }
 return (hash(Data(pixels)),n,n==0 ? [] : [minX,minY,maxX+1,maxY+1])
}
func observe(_ file:URL)throws->Observation {
 let data=try Data(contentsOf:file);let ext=file.pathExtension.lowercased()
 if ext=="png" {
  guard let source=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(source)==1,let image=CGImageSourceCreateImageAtIndex(source,0,nil) else { throw NSError(domain:"ReaderPNG",code:1) }
  let w=image.width,h=image.height;let (digest,ink,bounds)=try bitmap(w,h){$0.draw(image,in:CGRect(x:0,y:0,width:w,height:h))}
  guard ink>0 else {throw NSError(domain:"ReaderPNG",code:2)}
  return .init(filename:file.lastPathComponent,format:"png",rawSHA256:hash(data),pixelSHA256:digest,byteCount:data.count,pixelWidth:w,pixelHeight:h,nontransparentPixels:ink,inkBoundsPixels:bounds,pdfPageCount:nil,mediaBox:nil,cropBox:nil)
 }
 guard ext=="pdf",let pdfkit=PDFDocument(data:data),pdfkit.pageCount==1,let pdfkitPage=pdfkit.page(at:0),let provider=CGDataProvider(data:data as CFData),let document=CGPDFDocument(provider),document.numberOfPages==1,let page=document.page(at:1) else { throw NSError(domain:"ReaderPDF",code:1) }
 let media=page.getBoxRect(.mediaBox),crop=page.getBoxRect(.cropBox),kit=pdfkitPage.bounds(for:.mediaBox);guard media==kit,media.width>0,media.height>0 else {throw NSError(domain:"ReaderPDF",code:2)}
 let w=Int(ceil(media.width*2)),h=Int(ceil(media.height*2));let (digest,ink,bounds)=try bitmap(w,h){context in context.scaleBy(x:2,y:2);context.translateBy(x:-media.origin.x,y:-media.origin.y);context.drawPDFPage(page)}
 guard ink>0 else {throw NSError(domain:"ReaderPDF",code:3)}
 return .init(filename:file.lastPathComponent,format:"pdf",rawSHA256:hash(data),pixelSHA256:digest,byteCount:data.count,pixelWidth:w,pixelHeight:h,nontransparentPixels:ink,inkBoundsPixels:bounds,pdfPageCount:document.numberOfPages,mediaBox:.init(x:media.origin.x,y:media.origin.y,width:media.width,height:media.height),cropBox:.init(x:crop.origin.x,y:crop.origin.y,width:crop.width,height:crop.height))
}
let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let files=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil).filter { ["pdf","png"].contains($0.pathExtension.lowercased()) }.sorted{$0.lastPathComponent<$1.lastPathComponent}
let observations=try files.map(observe);guard observations.count==8 else {throw NSError(domain:"Reader",code:3)}
let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys,.withoutEscapingSlashes];let data=try encoder.encode(observations);try data.write(to:directory.appendingPathComponent("reader.json"),options:.withoutOverwriting)
print("independently read",observations.count,"SwiftUI PNG artifacts")
