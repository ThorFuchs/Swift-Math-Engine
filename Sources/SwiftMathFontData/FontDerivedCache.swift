import Foundation
import SwiftMathModel

/// Process-wide memo of values that are derived only from hash-checked font
/// bytes, such as glyph inventories. `OpenTypeFontData` checks its bytes
/// against the resource and MATH hashes, so those hashes identify every value
/// derived from it. Failures are not memoized.
package final class FontDerivedCache: @unchecked Sendable {
    package static let shared = FontDerivedCache()
    private let lock = NSLock()
    private var values: [AnyHashable: Any] = [:]

    package func value<T: Sendable>(_ key: AnyHashable, _ make: () throws -> T) throws -> T {
        lock.lock()
        if let cached = values[key] as? T { lock.unlock(); return cached }
        lock.unlock()
        let made = try make()
        lock.lock(); values[key] = made; lock.unlock()
        return made
    }
}

/// The identity of a value derived from one decoded font.
package struct FontDerivedKey: Hashable, Sendable {
    let kind: String
    let resource: FontResource
    let mathSHA256: SHA256Digest
    let detail: String
    let extra: Data?
    package init(_ kind: String, _ data: OpenTypeFontData, _ detail: String = "", extra: Data? = nil) {
        self.kind = kind; resource = data.resource; mathSHA256 = data.mathSHA256
        self.detail = detail; self.extra = extra
    }
}
