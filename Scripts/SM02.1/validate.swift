import Foundation
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws { if !condition() { throw NSError(domain: message, code: 1) } }
func read(_ path: String) throws -> String { try String(contentsOfFile: path, encoding: .utf8) }
func json(_ path: String) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any] }
func matches(_ pattern: String, _ text: String) throws -> [[String]] {
    let regex = try NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]); let ns = text as NSString
    return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) } }
}
let root=CommandLine.arguments[1], out=CommandLine.arguments[2], platform=CommandLine.arguments[3], revision=CommandLine.arguments[4]
let plan=try json(root+"/Docs/SM02.1/TestPlan.json")
let expected=plan["tests"] as! [String]
try require(expected.count == 78 && Set(expected).count == 78, "invalid frozen membership")
let discovery=try read(out+"/discover.log")
let listed=try matches("(?m)^((?:SwiftMath|RhoeMath|SM02Foundation)[A-Za-z0-9_]+\\.[^\\n]+)$",discovery).map{$0[1]}
try require(listed.count == expected.count && Set(listed) == Set(expected), "discovered membership mismatch")
func method(_ s: String) -> String {
    let tail = s.contains("/") ? String(s.split(separator:"/").last!) : String(s.split(separator:".").last!)
    return tail.replacingOccurrences(of:"()",with:"")
}
let expectedMethods=Set(expected.map(method)); try require(expectedMethods.count == expected.count,"ambiguous test method")
let log=try read(out+"/test.log")
func outcomes(_ word: String) throws -> [String] {
    let x=try matches("Test Case [^\\n]*?(test[A-Za-z0-9_]+)[^\\n]* " + word,log).map{$0[1]}
    let s=try matches("Test ([A-Za-z0-9_]+)\\(\\) " + word,log).map{$0[1]}
    return x+s
}
let started=try outcomes("started"), passed=try outcomes("passed")
try require(started.count==78 && Set(started)==expectedMethods && passed.count==78 && Set(passed)==expectedMethods,"executed or passed membership mismatch")
try require(!log.lowercased().contains(" skipped"),"skipped test")
let oracle=(try json(root+"/Docs/SM02.1/RegistryOracle.json"))["cases"] as! [String:[String:Any]]
let found=try matches("SM02_REGISTRY id=(\\S+) bytes=(\\d+) sha256=([0-9a-f]{64})",log)
var observations:[String:[String:Any]]=[:]
for x in found { try require(observations[x[1]] == nil,"duplicate registry"); observations[x[1]]=["bytes":Int(x[2])!,"sha256":x[3]] }
try require(found.count==24 && NSDictionary(dictionary:observations).isEqual(to:oracle),"donor registry comparison")
let vectors=(try json(root+"/Scripts/SM01/plan.json"))["vectors"] as! [String:String]
func validateVectors(_ marker:String,_ provider:String) throws {
    let rows=try matches(marker+" id=([^ ]+) provider=(.*?) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})",log)
    var d:[String:String]=[:]
    for r in rows { try require(d[r[1]] == nil && r[2] == provider && r[3].split(separator:":").count==32 && r[3].replacingOccurrences(of:":",with:"")==r[4],"digest bytes or provider"); d[r[1]]=r[4] }
    try require(rows.count==7 && d==vectors,"bootstrap vectors")
}
try validateVectors("SM01_VECTOR",platform == "linux" ? "Swift Crypto" : "CryptoKit")
if platform == "macos" { try validateVectors("SM01_DIRECT","CryptoKit") }
let rootPins=(try json(out+"/Package.resolved.before"))["pins"] as! [[String:Any]]
let clientPins=(try json(out+"/client-Package.resolved"))["pins"] as! [[String:Any]]
func pins(_ rows:[[String:Any]]) throws -> [String:[String:Any]] { var d:[String:[String:Any]]=[:]; for row in rows { let id=row["identity"] as! String; try require(d[id]==nil,"duplicate pin"); d[id]=row }; return d }
let a=try pins(rootPins), b=try pins(clientPins)
try require(Set(a.keys)==Set(["swift-crypto","swift-asn1"]) && Set(b.keys)==Set(["swift-crypto","swift-asn1","swift-math-engine"]),"pin membership")
for (id,url,version,rev) in [("swift-crypto","https://github.com/apple/swift-crypto.git","5.2.0","b0b1963823fe828065ef49c09c8c9489f43cf7be"),("swift-asn1","https://github.com/apple/swift-asn1.git","1.7.5","97fd57437fc94cfa6b62f2b8f84c50f433534e17")] {
 for p in [a[id]!,b[id]!] { let s=p["state"] as! [String:String]; try require(p["kind"] as? String == "remoteSourceControl" && p["location"] as? String == url && s["version"] == version && s["revision"] == rev,"dependency pin") }
}
let engine=b["swift-math-engine"]!; try require(engine["location"] as? String == "https://github.com/ThorFuchs/Swift-Math-Engine.git" && (engine["state"] as! [String:String])["revision"] == revision,"client origin")
let clientLog=try read(out+"/client-run.log"); try require(clientLog.contains("SM02_CLIENT bundle=verified notation=validated source=verified altered=rejected"),"client outcomes")
let result:[String:Any]=["schema":"SM02.1.observations.v1","platform":platform,"revision":revision,"discovered":listed.sorted(),"executed":started.sorted(),"passed":passed.sorted(),"skipped":[],"registry":observations,"bootstrapVectors":vectors,"client":"bundle=verified notation=validated source=verified altered=rejected","clientPins":"matched"]
let data=try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]); try data.write(to: URL(fileURLWithPath:out+"/observations.json"))
print("SM02.1 evidence validation passed")
