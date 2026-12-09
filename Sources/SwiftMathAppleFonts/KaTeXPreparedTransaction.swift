import CoreText
import Darwin
import SwiftMathModel
import SwiftMathFontData
import SwiftMathNativeContracts

/// Opt-in synchronous lifetime, separate from the default fresh-per-request owner.
/// Retains verified CGFonts/portable metrics between requests on one physical thread.
/// No notation, layout, request token or CTFont is cached. All callbacks are synchronous.
package final class KaTeXPreparedTransaction: NativeFontAccess, MathResourcePreparing {
    package static let revision = "W09.C.prepared-transaction.v1"
    package let registry: RegistryIdentity
    package let schemaVersion: Int
    package let notationProducer: NotationProducer
    package let maximumRequests: Int
    package var closure: FontClosure { provider.closure }
    package var metrics: PreparedKaTeXMetrics { provider.metrics }
    package var providerRevision: String { provider.producerRevision }
    private let provider: KaTeXFontProvider
    private let thread: pthread_t
    private var tokens: Set<RequestToken> = []
    private var active = false
    private var closed = false

    private init(context: KaTeXPreparationContext, registry: RegistryIdentity,
                 schemaVersion: Int, notationProducer: NotationProducer, maximumRequests: Int, selection: FontStyleSelection?,
                 operatorSelection: OperatorDelimiterSelection?, tableSelection: TableSelection?,
                 authoringSelection: AuthoringSelection?, featureSelection: FeatureSelection?) throws {
        guard (1...16_384).contains(maximumRequests), (context.usesSymbolContract ? schemaVersion == context.notationSchemaVersion : (1...2).contains(schemaVersion)) else {
            throw ContractError.invalid("Invalid bounded transaction size/schema")
        }
        self.registry = registry; self.schemaVersion = schemaVersion
        self.notationProducer = notationProducer; self.maximumRequests = maximumRequests
        thread = pthread_self()
        if let selection, selection.registry != registry { throw ContractError.invalid("Transaction selection registry mismatch") }
        if let operatorSelection, operatorSelection.registry != registry { throw ContractError.invalid("Transaction operator selection registry mismatch") }
        if let tableSelection, tableSelection.registry != registry { throw ContractError.invalid("Transaction table selection registry mismatch") }
        if let authoringSelection, authoringSelection.registry != registry { throw ContractError.invalid("Transaction authoring selection registry mismatch") }
        provider = try KaTeXFontProvider(context: context, selection: selection, operatorSelection: operatorSelection, tableSelection: tableSelection, authoringSelection: authoringSelection, featureSelection: featureSelection)
    }

    /// The result must be portable/Sendable. Apple handles and this owner are not Sendable.
    /// On success or throw, the owner is closed once before returning to the caller.
    package static func withOwner<Value: Sendable>(context: KaTeXPreparationContext,
        registry: RegistryIdentity, schemaVersion: Int, notationProducer: NotationProducer,
        maximumRequests: Int = 256, selection: FontStyleSelection? = nil, operatorSelection: OperatorDelimiterSelection? = nil,
        tableSelection: TableSelection? = nil, authoringSelection: AuthoringSelection? = nil, featureSelection: FeatureSelection? = nil,
        body: (KaTeXPreparedTransaction) throws -> Value) throws -> Value {
        let owner = try Self(context: context, registry: registry, schemaVersion: schemaVersion,
            notationProducer: notationProducer, maximumRequests: maximumRequests, selection: selection, operatorSelection: operatorSelection, tableSelection: tableSelection, authoringSelection: authoringSelection, featureSelection: featureSelection)
        do {
            let value = try body(owner)
            try owner.close()
            return value
        } catch {
            try owner.close()
            throw error
        }
    }

    /// Each request supplies its full immutable notation/budgets/profile/resources anew.
    /// A duplicate token, mismatch, budget exhaustion or thrown body invalidates
    /// the entire transaction; continuation cannot turn that failure into a stale result.
    /// A recursive perform is rejected before touching the current request state.
    package func perform<Value: Sendable>(token: RequestToken, request: LayoutRequest,
        body: (KaTeXPreparedTransaction) throws -> Value) throws -> Value {
        try checkThread()
        guard !closed, !active else { throw ContractError.invalid("Closed/reentrant prepared transaction") }
        do {
            guard !token.id.isEmpty, token.id.utf8.count <= 1024, tokens.count < maximumRequests, !tokens.contains(token),
                  request.resources == closure, request.profile == provider.context.layoutProfile,
                  request.notation.schemaVersion == schemaVersion,
                  request.notation.draft.registry == registry,
                  request.notation.draft.producer == notationProducer else {
                throw ContractError.invalid("Prepared transaction token/budget/context mismatch")
            }
            tokens.insert(token)
            active = true
            defer { active = false }
            return try body(self)
        } catch {
            active = false
            try close()
            throw error
        }
    }

    package func prepare(_ request: ResourcePreparationRequest) throws -> ResourcePreparationOutcome {
        try checkActive()
        return try provider.prepare(request)
    }
    package func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                                 body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        try checkActive()
        return try provider.withVerifiedFont(id, pointSize: pointSize, body: body)
    }
    package func close() throws {
        try checkThread()
        guard !active else { throw ContractError.invalid("Cannot close an active prepared transaction") }
        guard !closed else { return }
        try provider.close()
        closed = true
    }
    private func checkActive() throws {
        try checkThread()
        guard active, !closed else { throw ContractError.invalid("Native access requires an active transaction request") }
    }
    private func checkThread() throws {
        guard pthread_equal(thread, pthread_self()) != 0 else {
            throw ContractError.invalid("Prepared transaction used outside its creating thread")
        }
    }
}
