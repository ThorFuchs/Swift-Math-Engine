import Foundation
import SwiftMathModel
import SwiftMathCatalog

/// One fixture's actual, independently staged result. Saved decoding is
/// inspection; it never authenticates a live token, resource owner or execution.
package struct W23CurrentReport: Codable, Sendable {
    package static let limitsRevision = "E24.CurrentReportLimits.v1"
    /// The existing Lab transport allows 32 MiB/PDF and 128 MiB/artifact set.
    /// Keep those bounds explicit here; the file bound includes base64 expansion,
    /// all model copies, diagnostics, reference and Presentation together.
    package static let maximumFileBytes = 128 * 1024 * 1024
    package static let maximumPDFBytes = 32 * 1024 * 1024
    package static let maximumMathMLBytes = 8_388_608
    /// Messages have no smaller hidden per-message truncation. This is the
    /// maximum total diagnostic data within the bounded complete report file.
    package static let maximumDiagnosticBytes = maximumFileBytes
    package let revision: String
    package let identity: W23ReferenceRequestIdentity
    package let library: FixtureLibraryIdentity
    package let execution: AdmittedNativeExecutionEvidence
    package let nativePDF: Data?
    /// nil is notRun, including an early bootstrap error. A reference observation
    /// or emitted Presentation document does not certify a native comparison.
    package let reference: W23ReferencePublication?
    package let presentation: W23PresentationPublication?
    package let comparison: String

    package init(identity:W23ReferenceRequestIdentity, library:FixtureLibraryIdentity,
                execution:AdmittedNativeExecutionEvidence, nativePDF:Data?,
                reference:W23ReferencePublication? = nil, presentation:W23PresentationPublication? = nil) throws {
        revision = identity.request.registry == (try W24Contract.sourceRegistry)
            ? "W24.CurrentFixtureReport.v1" : "W23.CurrentFixtureReport.v1"
        self.identity=identity; self.library=library; self.execution=execution; self.nativePDF=nativePDF
        self.reference=reference; self.presentation=presentation; comparison="notRun"
        try ReportEncodingBudget.validate(self,limit:Self.maximumFileBytes)
        let canonical = try execution.binding.selection == .rc1OpenTypeBraceLabels
            ? FixtureLibrary.loadRC1BraceLabels()
            : execution.binding.selection == .rc1OpenTypeStructural ? FixtureLibrary.loadRC1Structural()
            : execution.binding.selection.isEverydaySource
                ? FixtureLibrary.loadE25CurrentNative() : FixtureLibrary.loadW24Canonical()
        guard library == canonical.identity,
              canonical.snapshot.fixtures.contains(where:{$0.id == identity.fixtureID}),
              execution.binding.registry == identity.request.registry,
              execution.binding.profile == identity.nativeProfile,
              try InspectionEncoding.encode(execution.request) == InspectionEncoding.encode(identity.request),
              try InspectionEncoding.encode(execution.token) == InspectionEncoding.encode(identity.token) else {
            throw ContractError.invalid("Current report source/library/backend/token differs")
        }
        // No guessed new card: this remains unavailable until the real shared
        // binding and this library's explicit association have been admitted.
        try canonical.validateNativeAssociation(execution.binding)
        try execution.validate()
        switch execution.drawing {
        case .drawn(let artifact):
            if !execution.cleanupDiagnostics.isEmpty {
                guard nativePDF == nil else { throw ContractError.invalid("Cleanup failure cannot publish a current PDF") }
            } else {
                guard let nativePDF, !nativePDF.isEmpty, nativePDF.count <= Self.maximumPDFBytes,
                      nativePDF.count == artifact.byteCount,
                      NativeEvidenceDigest.bytes(nativePDF) == artifact.sha256 else {
                    throw ContractError.invalid("Current report requires the exact bounded drawn PDF bytes")
                }
            }
        case .notRun,.failed:
            guard nativePDF == nil else { throw ContractError.invalid("PDF without actual successful drawing") }
        }
        try reference?.validateCurrent(identity)
        if let reference {
            guard try InspectionEncoding.encode(reference.identity) == InspectionEncoding.encode(identity) else {
                throw ContractError.invalid("Reference request identity bytes differ")
            }
        }
        if let presentation {
            try presentation.validateCurrent(identity)
            guard try InspectionEncoding.encode(presentation.identity) == InspectionEncoding.encode(identity) else {
                throw ContractError.invalid("Presentation request identity bytes differ")
            }
            guard case .completed(.compiled(let actual)) = execution.compilation,
                  try InspectionEncoding.encode(actual) == InspectionEncoding.encode(presentation.compilation) else {
                throw ContractError.invalid("Presentation differs from the actual compilation")
            }
            if case .exported(let bundle) = presentation.outcome {
                guard bundle.markup.utf8.count <= Self.maximumMathMLBytes else { throw ContractError.limitExceeded("Current report MathML bytes") }
            }
        }
        _ = try encodedData()
    }

    /// Staleness check only. Matching keys alone do not authorize saved bytes as
    /// live output: publication/export must also call validateCurrentExecution.
    package func validateCurrent(key:W23ReferenceRequestIdentity, library:FixtureLibraryIdentity,
                                binding:AdmittedNativeBinding) throws {
        try ReportEncodingBudget.validate(key,limit:Self.maximumFileBytes)
        guard try InspectionEncoding.encode(identity) == InspectionEncoding.encode(key),
              try InspectionEncoding.encode(self.library) == InspectionEncoding.encode(library),
              try InspectionEncoding.encode(execution.binding) == InspectionEncoding.encode(binding) else {
            throw ContractError.invalid("Saved report differs from independently current request/library/binding")
        }
    }
    /// Compare against the store's independently produced current values. An
    /// attacker who rehashes a saved PDF, CSS or valid-looking model cannot turn
    /// that saved payload into the current result by keeping the same key.
    package func validateCurrentExecution(key:W23ReferenceRequestIdentity, library:FixtureLibraryIdentity,
        binding:AdmittedNativeBinding, execution:AdmittedNativeExecutionEvidence, nativePDF:Data?,
        reference:W23ReferencePublication?, presentation:W23PresentationPublication?) throws {
        try validateCurrent(key:key,library:library,binding:binding)
        try ReportEncodingBudget.validate(execution,limit:Self.maximumFileBytes)
        try ReportEncodingBudget.validate(reference,limit:Self.maximumFileBytes)
        try ReportEncodingBudget.validate(presentation,limit:Self.maximumFileBytes)
        guard try InspectionEncoding.encode(self.execution) == InspectionEncoding.encode(execution), self.nativePDF == nativePDF,
              try InspectionEncoding.encode(self.reference) == InspectionEncoding.encode(reference),
              try InspectionEncoding.encode(self.presentation) == InspectionEncoding.encode(presentation) else {
            throw ContractError.invalid("Saved report is not the store's actual current execution/publications")
        }
    }
    package static func checkedByteCount(_ parts:[Int], limit:Int = maximumFileBytes) throws -> Int {
        guard limit >= 0 else { throw ContractError.limitExceeded("Negative report limit") }
        var total=0
        for part in parts {
            guard part >= 0, part <= limit-total else { throw ContractError.limitExceeded("Current report byte allowance") }
            total += part
        }
        return total
    }
    package func encodedData() throws -> Data {
        try ReportEncodingBudget.validate(self,limit:Self.maximumFileBytes)
        let data=try InspectionEncoding.encode(self)
        _ = try Self.checkedByteCount([data.count])
        return data
    }
    package static func decode(_ data:Data) throws -> Self {
        _ = try checkedByteCount([data.count])
        return try JSONDecoder().decode(Self.self,from:data)
    }
    /// Bound file allocation before JSON decoding; the same handle is read in
    /// finite chunks and checked again if a concurrent writer grows the file.
    package static func read(from url:URL) throws -> Self {
        guard url.isFileURL else { throw ContractError.invalid("Current report must be a local file") }
        let values=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard values.isRegularFile == true, let size=values.fileSize else {
            throw ContractError.invalid("Current report must be a regular local file")
        }
        _ = try checkedByteCount([size])
        let handle=try FileHandle(forReadingFrom:url); defer { try? handle.close() }
        var data=Data()
        while let chunk=try handle.read(upToCount:1_048_576), !chunk.isEmpty {
            _ = try checkedByteCount([data.count,chunk.count]); data.append(chunk)
        }
        return try decode(data)
    }
    private enum CodingKeys:String,CodingKey { case revision,identity,library,execution,nativePDF,reference,presentation,comparison }
    package init(from decoder:any Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        try self.init(identity:c.decode(W23ReferenceRequestIdentity.self,forKey:.identity),
            library:c.decode(FixtureLibraryIdentity.self,forKey:.library),
            execution:c.decode(AdmittedNativeExecutionEvidence.self,forKey:.execution),
            nativePDF:c.decodeIfPresent(Data.self,forKey:.nativePDF),
            reference:c.decodeIfPresent(W23ReferencePublication.self,forKey:.reference),
            presentation:c.decodeIfPresent(W23PresentationPublication.self,forKey:.presentation))
        guard try c.decode(String.self,forKey:.revision) == revision,
              try c.decode(String.self,forKey:.comparison) == comparison else { throw ContractError.invalid("Changed current report revision/comparison") }
    }
}
