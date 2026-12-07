import Foundation

/// Exact binary resources only. C verifies bytes/native identity and owns preparation.
/// This is not a font resolver, semantic catalogue, metrics engine or Lab dependency.
public enum KaTeXFontAssets {
    public static let revision = "W01.katex-fonts.v1"
    public static let commit = "6ea2dc97188f0cc282e05a9690418ae7fe5457ba"
    public static var rootURL: URL {
        #if os(macOS)
        // macOS bundles put the copied directory inside Contents/Resources.
        Bundle.module.resourceURL!.appendingPathComponent("Resources", isDirectory: true)
        #else
        // iOS-family and Linux bundles put the copied directory at the bundle root.
        Bundle.module.bundleURL.appendingPathComponent("Resources", isDirectory: true)
        #endif
    }
    public static var inventoryURL: URL { rootURL.appendingPathComponent("font-inventory.json") }
    public static func fontURL(fileName: String) -> URL? {
        // The exact file list comes from the bundled immutable inventory; no fuzzy lookup.
        guard !fileName.isEmpty, fileName == (fileName as NSString).lastPathComponent,
              fileName.hasPrefix("KaTeX_"), fileName.hasSuffix(".ttf") else { return nil }
        let url = rootURL.appendingPathComponent("Fonts", isDirectory: true).appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
