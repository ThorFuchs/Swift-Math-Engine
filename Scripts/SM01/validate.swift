import Foundation

func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw NSError(domain: message, code: 1) }
}
func read(_ path: String) throws -> String { try String(contentsOfFile: path, encoding: .utf8) }
func json(_ path: String) throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
}
func matches(_ pattern: String, _ text: String) throws -> [[String]] {
    let regex = try NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
    let ns = text as NSString
    return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}
let root = CommandLine.arguments[1], out = CommandLine.arguments[2], platform = CommandLine.arguments[3], revision = CommandLine.arguments[4]
let plan = try json(root + "/Scripts/SM01/plan.json")
let expectedTests = Set(plan["tests"] as! [String])
let vectors = plan["vectors"] as! [String: String]
let discovery = try read(out + "/discover.log")
let listed = try matches("(?m)^[^\\n]*/(test[A-Za-z0-9_]+)\\s*$", discovery).map { $0[1] }
try require(listed.count == expectedTests.count && Set(listed) == expectedTests, "discovery membership")
let testLog = try read(out + "/test.log")
let starts = try matches("Test Case [^\\n]*?(test[A-Za-z0-9_]+)[^\\n]* started", testLog).map { $0[1] }
let passes = try matches("Test Case [^\\n]*?(test[A-Za-z0-9_]+)[^\\n]* passed", testLog).map { $0[1] }
try require(starts.count == expectedTests.count && Set(starts) == expectedTests, "execution membership")
try require(passes.count == expectedTests.count && Set(passes) == expectedTests, "pass membership")
try require(!testLog.lowercased().contains(" skipped"), "skipped test")
func checkVectors(_ label: String, _ provider: String) throws -> [String: String] {
    let entries = try matches("\\b" + label + " id=([^ ]+) provider=([^ ]+(?: [^ ]+)?) bytes=([0-9a-f:]+) hex=([0-9a-f]{64})", testLog)
    var actual: [String: String] = [:]
    for e in entries {
        try require(actual[e[1]] == nil, "duplicate vector")
        try require(e[2] == provider && e[3].replacingOccurrences(of: ":", with: "") == e[4] && e[3].split(separator: ":").count == 32, "provider or raw bytes")
        actual[e[1]] = e[4]
    }
    try require(actual == vectors, "vector membership or value")
    return actual
}
let actual = try checkVectors("SM01_VECTOR", platform == "linux" ? "Swift Crypto" : "CryptoKit")
if platform == "macos" { _ = try checkVectors("SM01_DIRECT", "CryptoKit") }
else { try require(!testLog.contains("SM01_DIRECT"), "unexpected direct provider") }
let base = try json(out + "/Package.resolved.before")
let client = try json(out + "/client-Package.resolved")
func index(_ root: [String: Any]) throws -> [String: [String: Any]] {
    let entries = root["pins"] as! [[String: Any]]
    var result: [String: [String: Any]] = [:]
    for e in entries {
        let id = e["identity"] as! String
        try require(result[id] == nil, "duplicate pin")
        result[id] = e
    }
    return result
}
let b = try index(base), c = try index(client)
try require(Set(b.keys) == Set(["swift-crypto", "swift-asn1"]) && Set(c.keys) == Set(["swift-crypto", "swift-asn1", "swift-math-engine"]), "pin membership")
for (id, location, version, rev) in [
    ("swift-crypto", "https://github.com/apple/swift-crypto.git", "5.2.0", "b0b1963823fe828065ef49c09c8c9489f43cf7be"),
    ("swift-asn1", "https://github.com/apple/swift-asn1.git", "1.7.5", "97fd57437fc94cfa6b62f2b8f84c50f433534e17")
] {
    for entry in [b[id]!, c[id]!] {
        let state = entry["state"] as! [String: String]
        try require(entry["kind"] as? String == "remoteSourceControl" && entry["location"] as? String == location && state["version"] == version && state["revision"] == rev, "pin origin or identity")
    }
}
let engine = c["swift-math-engine"]!
try require(engine["kind"] as? String == "remoteSourceControl" && engine["location"] as? String == "https://github.com/ThorFuchs/Swift-Math-Engine.git" && (engine["state"] as! [String: String])["revision"] == revision, "client package origin")
let clientRun = try read(out + "/client-run.log")
try require(clientRun.contains("SM01_CLIENT match=true changed=false malformed=typed-rejection"), "client outcomes")
let graph = try json(out + "/symbols/SwiftMathBootstrap.symbols.json")
let symbols = graph["symbols"] as! [[String: Any]]
let declarations = symbols.flatMap { ($0["declarationFragments"] as? [[String: Any]] ?? []).compactMap { $0["spelling"] as? String } }.joined()
try require(!declarations.contains("CryptoKit") && !declarations.contains("Crypto.") && declarations.contains("matches") && declarations.contains("UInt8") && declarations.contains("String"), "public signature")
let objects = try read(out + "/client-objects.list")
let linked = try read(out + "/client-linked.log")
let linkedSymbols = try read(out + "/client-symbols.log")
func hasTarget(_ name: String) -> Bool {
    objects.contains("/" + name + ".build/") || objects.contains("/" + name + "-t.build/")
}
let dependencyTargets = ["CCryptoBoringSSL", "CryptoBoringWrapper", "CXKCP", "CXKCPShims", "Crypto"]
if platform == "linux" {
    for target in dependencyTargets { try require(hasTarget(target), "missing compiled target: " + target) }
    try require(linkedSymbols.contains("CCryptoBoringSSL_") && linkedSymbols.contains("$s6Crypto"), "Linux linked provider symbols")
} else {
    try require(linked.contains("/System/Library/Frameworks/CryptoKit.framework/"), "CryptoKit framework linkage")
    for target in dependencyTargets { try require(!hasTarget(target), "unexpected compiled target: " + target) }
    try require(!linkedSymbols.contains("CCryptoBoringSSL_"), "unexpected BoringSSL linkage")
}
let receipt: [String: Any] = ["schema":"SM01-Q.observations.v1", "platform":platform, "revision":revision, "discovered":listed.sorted(), "executed":starts.sorted(), "passed":passes.sorted(), "skipped":[], "provider":platform == "linux" ? "Swift Crypto" : "CryptoKit", "directCryptoKit":platform == "macos", "vectors":actual, "client":"match=true changed=false malformed=typed-rejection", "clientPinOrigins":"matched", "publicSignature":"Swift types; no CryptoKit or Crypto", "clientClosure":platform == "linux" ? "Swift Crypto targets and BoringSSL symbols present" : "CryptoKit framework; no Swift Crypto target objects or BoringSSL symbols"]
let data = try JSONSerialization.data(withJSONObject: receipt, options: [.prettyPrinted, .sortedKeys])
try data.write(to: URL(fileURLWithPath: out + "/observations.json"))
print("SM01-Q observation validation passed")
