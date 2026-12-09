import CoreText
import SwiftMathModel

/// A checked record of individual font use, not complete artifact-closure or geometry evidence.
package struct FontUseReceipt: Sendable, Hashable {
    package let resource: FontResource
    package let pointSize: DrawingPoints
    package let providerRevision: String
    package init(requested: FontResource, actual: FontResource, requestedSize: DrawingPoints,
                actualSize: DrawingPoints, providerRevision: String) throws {
        guard requested == actual, requestedSize == actualSize, actualSize.value > 0,
              !providerRevision.isEmpty else {
            throw ContractError.invalid("Native provider did not honor exact resource/configuration/size")
        }
        resource = actual; pointSize = actualSize; self.providerRevision = providerRevision
    }
}

/// C implements this owner; D consumes it synchronously on the owner's serial execution context.
/// This protocol and its native handles are deliberately not Sendable.
package protocol NativeFontAccess: AnyObject {
    var closure: FontClosure { get }

    /// Verify actual binary/face/axes/features before calling body exactly once.
    /// The callback cannot escape; CTFont use must remain in this scope and owner lifetime.
    func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt

    /// Release only registrations owned here; report cleanup failure and reject later use.
    func close() throws
}
