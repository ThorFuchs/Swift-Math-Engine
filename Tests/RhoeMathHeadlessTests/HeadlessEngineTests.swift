import Foundation
import CoreGraphics
import CoreText
import Darwin
import ImageIO
import Testing
@testable import RhoeMathHeadless
import RhoeMathModel
import RhoeMathNativeContracts
import RhoeMathOpenTypeResources

private final class DrawingFault: @unchecked Sendable {
    private let lock = NSLock()
    private var accesses = 0
    private var closed: [Bool] = []
    func shouldFail() -> Bool { lock.withLock { accesses += 1; return accesses == 2 } }
    func recordClose(_ success: Bool) { lock.withLock { closed.append(success) } }
    var observation: (Int, [Bool]) { lock.withLock { (accesses, closed) } }
}
private final class FaultingDrawingFonts: NativeFontAccess {
    let base: any NativeFontAccess
    let fault: DrawingFault
    init(_ base: any NativeFontAccess, _ fault: DrawingFault) { self.base = base; self.fault = fault }
    var closure: FontClosure { base.closure }
    func withVerifiedFont(_ id: FontID, pointSize: DrawingPoints,
                          body: (CTFont) throws -> Void) throws -> FontUseReceipt {
        if fault.shouldFail() { throw Failure.injected }
        return try base.withVerifiedFont(id, pointSize: pointSize, body: body)
    }
    func close() throws { try base.close() }
    enum Failure: Error { case injected }
}

private final class ConcurrentPublicationGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var threads = Set<UInt64>()
    private var arrivals = 0
    private var timedOut = false
    func rendezvous() {
        var thread: UInt64 = 0
        _ = pthread_threadid_np(nil, &thread)
        condition.lock()
        arrivals += 1
        threads.insert(thread)
        condition.broadcast()
        let deadline = Date().addingTimeInterval(15)
        while arrivals < 3 && !timedOut {
            if !condition.wait(until: deadline) { timedOut = true; condition.broadcast() }
        }
        condition.unlock()
    }
    var observation: (Int, Int, Bool) {
        condition.lock(); defer { condition.unlock() }
        return (arrivals, threads.count, timedOut)
    }
}

@Test func headlessUnicodeCompositionSelectsFractionsAndEmptyWithoutChangingV4Legacy() throws {
    let source = #"\text{é ü £ $\frac{x}{y}$}"#
    let engine = HeadlessEngine()
    do {
        _ = try engine.render(.init(source: source, input: .mixedTextUnicode, output: .pdf(.openType)))
        Issue.record("Frozen V4 projection unexpectedly admitted fractions")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .projection) }

    let pdf = try engine.render(.init(source: source, documentID: "s2-unicode-composition", revision: 1,
                                      input: .mixedTextUnicodeComposition, output: .pdf(.openType)))
    let png = try engine.render(.init(source: source, documentID: "s2-unicode-composition", revision: 1,
                                      input: .mixedTextUnicodeComposition, output: .png(.openType, pixelsPerPoint: 2)))
    let mathML = try engine.render(.init(source: source, documentID: "s2-unicode-composition", revision: 1,
                                         input: .mixedTextUnicodeComposition, output: .presentationMathML))
    #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
    #expect(pdf.sourceProfile == .katex0191TextV4 && pdf.compilerProducer == "E26.B.TeX.text.inline.v4")
    #expect(pdf.layoutProducer == .layoutEngine(revision: "S2.C.STIX-unicode-fraction.v1"))
    #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
    #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
    let markup = String(decoding: mathML.data, as: UTF8.self)
    #expect(markup.contains("<mfrac") && markup.contains("é") && markup.contains("ü"))
    #expect(mathML.sourceProfile == pdf.sourceProfile && mathML.compilerProducer == pdf.compilerProducer)
    let blank = try engine.render(.init(source: #"\text{ }"#, input: .mixedTextUnicodeComposition, output: .pdf(.openType)))
    #expect((blank.metrics?.advance.value ?? 0) > 0 && blank.metrics?.inkBounds.width.value == 0)
    let empty = try engine.render(.init(source: #"\text{}"#, input: .mixedTextUnicodeComposition, output: .pdf(.openType)))
    #expect(empty.metrics?.advance.value == 0)
    do {
        _ = try engine.render(.init(source: #"\text{}"#, input: .mixedTextUnicodeComposition, output: .pdf(.openType), padding: 0))
        Issue.record("A zero-size output frame unexpectedly succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .output) }
    do {
        _ = try engine.render(.init(source: #"\text{é $\binom{x}{y}$}"#, input: .mixedTextUnicodeComposition, output: .pdf(.openType)))
        Issue.record("The new ruled-fraction selection unexpectedly admitted a barless fraction")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .projection) }
    if let path = ProcessInfo.processInfo.environment["RHOE_S2_COMPOSITION_ARTIFACT_DIR"] {
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try pdf.data.write(to: directory.appendingPathComponent("opentype.pdf"), options: .withoutOverwriting)
        try png.data.write(to: directory.appendingPathComponent("opentype.png"), options: .withoutOverwriting)
        try mathML.data.write(to: directory.appendingPathComponent("formula.mathml"), options: .withoutOverwriting)
        let css = try #require(mathML.stylesheet)
        try Data(css.utf8).write(to: directory.appendingPathComponent("formula.css"), options: .withoutOverwriting)
        let fonts: [[String: Any]] = pdf.fontResources.map {
            ["id": $0.id.rawValue, "sha256": $0.binarySHA256.hex, "postScriptName": $0.postScriptName, "faceIndex": $0.faceIndex]
        }
        let meta: [String: Any] = ["kind": "RC1.S2.UnicodeCompositionActual.v1", "source": source,
            "sourceProfile": pdf.sourceProfile.rawValue, "registry": pdf.registry.revision,
            "registrySHA256": pdf.registry.digest.hex, "compiler": pdf.compilerProducer,
            "layoutProfile": pdf.layoutProfile?.rawValue as Any? ?? NSNull(),
            "layoutProducer": pdf.layoutProducer.map { String(describing: $0) } as Any? ?? NSNull(),
            "renderer": pdf.rendererRevision as Any? ?? NSNull(), "mathMLProducer": mathML.mathMLProducer as Any? ?? NSNull(),
            "mathMLTarget": mathML.mathMLTarget?.rawValue as Any? ?? NSNull(), "fonts": fonts]
        try JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("metadata.json"), options: .withoutOverwriting)
    }
}

@Test func headlessExplicitUnicodeTextUsesV4OpenTypeAndMathML() throws {
    let source = #"\text{é ü £ $x$}"#
    let engine = HeadlessEngine()
    let pdf = try engine.render(.init(source: source, documentID: "s2-unicode", revision: 1,
                                      input: .mixedTextUnicode, output: .pdf(.openType)))
    #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
    #expect(pdf.sourceProfile.rawValue == "KaTeXCompatibility.v0_19_1.text.v4")
    #expect(pdf.compilerProducer == "E26.B.TeX.text.inline.v4")
    #expect(pdf.backend == .openType && !pdf.fontResources.isEmpty)
    #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let png = try engine.render(.init(source: source, input: .mixedTextUnicode, output: .png(.openType, pixelsPerPoint: 2)))
    let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
    #expect(pdf.metrics == png.metrics)
    let mathML = try engine.render(.init(source: source, input: .mixedTextUnicode, output: .presentationMathML))
    let xml = String(decoding: mathML.data, as: UTF8.self)
    for scalar in ["é", "ü", "£", "x"] { #expect(xml.contains(scalar)) }
    #expect(mathML.sourceProfile == pdf.sourceProfile && mathML.compilerProducer == pdf.compilerProducer)
    #expect(mathML.mathMLProducer == "E26.M.presentation.text.expanded.v1")
    if let path = ProcessInfo.processInfo.environment["RHOE_S2_UNICODE_ARTIFACT_DIR"] {
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        try pdf.data.write(to: directory.appendingPathComponent("opentype.pdf"), options: .withoutOverwriting)
        try png.data.write(to: directory.appendingPathComponent("opentype.png"), options: .withoutOverwriting)
        try mathML.data.write(to: directory.appendingPathComponent("formula.mathml"), options: .withoutOverwriting)
        let css = try #require(mathML.stylesheet)
        try Data(css.utf8).write(to: directory.appendingPathComponent("formula.css"), options: .withoutOverwriting)
        let fonts: [[String: Any]] = pdf.fontResources.map {
            ["id": $0.id.rawValue, "sha256": $0.binarySHA256.hex, "postScriptName": $0.postScriptName, "faceIndex": $0.faceIndex]
        }
        let metadata: [String: Any] = ["kind": "RC1.S2.UnicodeActual.v1", "source": source,
            "sourceProfile": pdf.sourceProfile.rawValue, "registry": pdf.registry.revision,
            "registrySHA256": pdf.registry.digest.hex, "compiler": pdf.compilerProducer,
            "layoutProfile": pdf.layoutProfile?.rawValue as Any? ?? NSNull(),
            "layoutProducer": pdf.layoutProducer.map { String(describing: $0) } as Any? ?? NSNull(),
            "renderer": pdf.rendererRevision as Any? ?? NSNull(), "mathMLProducer": mathML.mathMLProducer as Any? ?? NSNull(),
            "mathMLTarget": mathML.mathMLTarget?.rawValue as Any? ?? NSNull(), "fonts": fonts]
        try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("metadata.json"), options: .withoutOverwriting)
    }
    let alpha = try engine.render(.init(source: #"\text{α}"#, input: .mixedTextUnicode, output: .pdf(.openType)))
    #expect(CGDataProvider(data: alpha.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)

    do {
        _ = try engine.render(.init(source: source, input: .mixedText, output: .presentationMathML))
        Issue.record("Frozen V3 selection unexpectedly admitted V4 Unicode")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        _ = try engine.render(.init(source: source, input: .mixedTextUnicode, output: .pdf(.kaTeXFonts)))
        Issue.record("V4 Unicode unexpectedly selected a KaTeX-font fallback")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .layout) }
    do {
        _ = try engine.render(.init(source: #"\text{Ж}"#, input: .mixedTextUnicode, output: .presentationMathML))
        Issue.record("Unselected Unicode unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        _ = try engine.render(.init(source: source, input: .mixedTextUnicode, mode: .display, output: .presentationMathML))
        Issue.record("V4 display text unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .request) }
}

@Test func headlessRealDrawingFailureClosesAndDoesNotPublish() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        for png in [false, true] {
            for existing in [false, true] {
                let fault = DrawingFault()
                let engine = HeadlessEngine(testHooks: .init(wrapDrawingFonts: { FaultingDrawingFonts($0, fault) },
                    ownerClosed: { fault.recordClose($0) }))
                let destination = directory.appendingPathComponent(UUID().uuidString)
                let original = Data("original".utf8)
                if existing { try original.write(to: destination) }
                let output: HeadlessOutput = png ? .png(backend, pixelsPerPoint: 2) : .pdf(backend)
                do {
                    _ = try engine.write(.init(source: "x", output: output), to: destination)
                    Issue.record("Injected drawing failure succeeded")
                } catch let failure as HeadlessFailure {
                    #expect(failure.stage == .drawing)
                    #expect(failure.message.contains("injected"))
                }
                let observation = fault.observation
                #expect(observation.0 == 2 && observation.1 == [true])
                if existing { #expect(try Data(contentsOf: destination) == original) }
                else { #expect(!FileManager.default.fileExists(atPath: destination.path)) }
                let recovered = try engine.write(.init(source: "x", output: output), to: destination)
                #expect(!recovered.data.isEmpty && fault.observation.1 == [true, true])
            }
        }
    }
}

@Test func headlessFileWriteFailureIsOutputErrorAndRecovers() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let parentFile = directory.appendingPathComponent("parent")
    let original = Data("untouched".utf8)
    try original.write(to: parentFile)
    let engine = HeadlessEngine()
    let request = HeadlessRequest(source: "x", output: .pdf(.kaTeXFonts))
    do {
        _ = try engine.write(request, to: parentFile.appendingPathComponent("child"))
        Issue.record("Writing through a regular file succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .output) }
    #expect(try Data(contentsOf: parentFile) == original)
    let recovered = try engine.write(request, to: directory.appendingPathComponent("recovered.pdf"))
    #expect(!recovered.data.isEmpty)
}

@Test func headlessInlineDisplayAndRepeatedResults() throws {
    let engine = HeadlessEngine()
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        for mode in [HeadlessMode.inline, .display] {
            let request = HeadlessRequest(source: #"\frac{x}{y}"#, mode: mode, output: .pdf(backend))
            let first = try engine.render(request), second = try engine.render(request)
            #expect(first.sourceDocument == second.sourceDocument && first.registry == second.registry)
            #expect(first.fontResources == second.fontResources && first.metrics == second.metrics)
            #expect(CGDataProvider(data: first.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            #expect(CGDataProvider(data: second.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
        }
    }
    do {
        _ = try engine.render(.init(source: #"\text{x}"#, input: .mixedText, mode: .display, output: .presentationMathML))
        Issue.record("Display mixed text unexpectedly accepted")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .request) }
}

@Test func headlessDrawBudgetPropagatesAndRecovers() throws {
    let engine = HeadlessEngine()
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        do {
            _ = try engine.render(.init(source: #"\frac{12}{3}"#, output: .pdf(backend), budgets: .init(drawOperations: 1)))
            Issue.record("Draw budget was bypassed")
        } catch let failure as HeadlessFailure {
            #expect([HeadlessStage.source, .projection, .layout].contains(failure.stage))
        }
        #expect(!(try engine.render(.init(source: "x", output: .pdf(backend))).data.isEmpty))
    }
}

@Test func headlessConcurrentRequestsUseIndependentOwners() async throws {
    let gate = ConcurrentPublicationGate()
    let engine = HeadlessEngine(testHooks: .init(beforePublication: { gate.rendezvous() }))
    try await withThrowingTaskGroup(of: HeadlessResult?.self) { group in
        for index in 0..<4 {
            group.addTask {
                let backend: HeadlessBackend = index.isMultiple(of: 2) ? .kaTeXFonts : .openType
                if index == 3 {
                    do {
                        _ = try engine.render(.init(source: #"\frac{"#, documentID: "concurrent-invalid", output: .pdf(backend)))
                        Issue.record("Concurrent invalid request unexpectedly succeeded")
                    } catch let failure as HeadlessFailure {
                        #expect(failure.stage == .source && !failure.diagnostics.isEmpty)
                    }
                    return nil
                }
                return try engine.render(.init(source: #"\frac{x}{y}"#, documentID: "concurrent-\(index)", output: .pdf(backend)))
            }
        }
        var ids = Set<String>()
        var failures = 0
        for try await result in group {
            guard let result else { failures += 1; continue }
            #expect(CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            #expect(!result.fontResources.isEmpty)
            ids.insert(result.sourceDocument.key.documentID)
        }
        #expect(ids.count == 3 && failures == 1)
    }
    let observed = gate.observation
    #expect(observed.0 == 3 && observed.1 >= 2 && !observed.2)
    print("S1 concurrent publication arrivals=\(observed.0), physicalThreads=\(observed.1), timedOut=\(observed.2)")
}

@Test func headlessCancellationAfterWorkClosesAndDoesNotPublish() async throws {
    for mathML in [false, true] {
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let fault = DrawingFault()
        let trace = SM0242CancellationTrace()
        let hooks = HeadlessTestHooks(beforePublication: {
            trace.mark("hook-enter")
            signal.yield(())
            trace.mark("after-yield")
            let result = release.wait(timeout: .now() + 15)
            trace.mark(result == .timedOut ? "wait-timeout" : "wait-released")
            trace.timedOut.withLock { $0 = (result == .timedOut) }
        }, ownerClosed: { fault.recordClose($0) })
        let engine = HeadlessEngine(testHooks: hooks)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("result")
        let original = Data("original".utf8)
        try original.write(to: destination)
        let output: HeadlessOutput = mathML ? .presentationMathML : .pdf(.kaTeXFonts)
        let task = Task.detached { try engine.write(.init(source: "x", output: output), to: destination) }
        var iterator = ready.makeAsyncIterator()
        _ = await iterator.next()
        trace.mark("parent-resumed")
        task.cancel(); trace.mark("cancel-returned"); release.signal(); signal.finish()
        do { _ = try await task.value; Issue.record("Cancelled request succeeded") }
        catch let failure as HeadlessFailure { #expect(failure.stage == .cancelled) }
        trace.mark("task-finished")
        let traceRecord: [String: Any] = ["format": mathML ? "mathml" : "pdf", "eventsNanoseconds": trace.events.withLock { $0 }, "timedOut": trace.timedOut.withLock { $0 }.map { String($0) } ?? "missing"]
        if let traceBytes = try? JSONSerialization.data(withJSONObject: traceRecord, options: [.sortedKeys]) {
            print("SM0242_ORIGINAL_CANCELLATION_TRACE " + String(decoding: traceBytes, as: UTF8.self))
        }
        #expect(try Data(contentsOf: destination) == original)
        #expect(fault.observation.1 == (mathML ? [] : [true]))
        // The synchronization hook is one-shot in this test; recovery uses the same unmodified configuration.
        release.signal()
        let recovered = try engine.write(.init(source: "x", output: output), to: destination)
        #expect(!recovered.data.isEmpty)
    }
}

@Test func headlessResourceCleanupReportsBothFailuresAndClosesOnce() throws {
    enum CleanupProblem: Error { case failed }
    var closes = 0
    do {
        let _: Int = try withHeadlessResource({
            throw HeadlessFailure(.layout, "original layout failure")
        }, close: {
            closes += 1
            throw CleanupProblem.failed
        })
        Issue.record("Expected both failures to be reported")
    } catch let failure as HeadlessFailure {
        #expect(failure.stage == .layout)
        #expect(failure.message.contains("original layout failure"))
        #expect(failure.message.contains("Resource cleanup failed"))
    }
    #expect(closes == 1)
    closes = 0
    do {
        let _: Int = try withHeadlessResource({ 42 }, close: {
            closes += 1
            throw CleanupProblem.failed
        })
        Issue.record("Expected a cleanup failure")
    } catch let failure as HeadlessFailure {
        #expect(failure.stage == .resources)
    }
    #expect(closes == 1)
}

@Test func headlessFractionProducesPDFPNGAndPresentationFromBothBackends() throws {
    let engine = HeadlessEngine()
    let text = #"\frac{x+1}{y}"#
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        let pdf = try engine.render(.init(source: text, output: .pdf(backend)))
        #expect(pdf.mediaType == "application/pdf")
        #expect(pdf.sourceDocument.text == text && pdf.backend == backend)
        #expect(pdf.layoutProducer != nil && pdf.rendererRevision != nil)
        #expect(pdf.sourceProfile.rawValue == "KaTeXCompatibility.v0_19_1")
        #expect(pdf.registry.revision == "E24.everyday-source.v1")
        #expect(pdf.compilerProducer == "W24.B.TeX.everyday.v1")
        #expect(!pdf.fontResources.isEmpty && (pdf.metrics?.advance.value ?? 0) > 0)
        #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
        let png = try engine.render(.init(source: text, output: .png(backend, pixelsPerPoint: 2)))
        #expect(png.mediaType == "image/png")
        let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
        #expect(image.width > 0 && image.height > 0)
        #expect(png.metrics == pdf.metrics)
    }
    let mathML = try engine.render(.init(source: text, output: .presentationMathML))
    #expect(mathML.mediaType == "application/mathml+xml")
    #expect(mathML.mathMLTarget?.rawValue == "urn:rhoe:mathml-presentation:w23:v1")
    #expect(String(decoding: mathML.data, as: UTF8.self).contains("<mfrac"))
    #expect(mathML.metrics == nil && mathML.viewport == nil)
}

@Test func headlessMixedStyledAccentUsesBothRealNativeBackendsAndMathML() throws {
    let engine = HeadlessEngine()
    let source = #"\text{speed \textbf{fast} $x$ \'{a}}"#
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        let result = try engine.render(.init(source: source, input: .mixedText, output: .pdf(backend)))
        #expect(result.sourceProfile.rawValue == "KaTeXCompatibility.v0_19_1.text.v3")
        #expect(result.compilerProducer == "E26.B.TeX.text.inline.v3")
        #expect(!result.fontResources.isEmpty)
        #expect(CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    }
    let result = try engine.render(.init(source: source, input: .mixedText, output: .presentationMathML))
    let xml = String(decoding: result.data, as: UTF8.self)
    #expect(xml.contains("<mover") && xml.contains("<mtext"))
    #expect(result.mathMLTarget?.rawValue == "urn:rhoe:mathml-presentation:w23:v1")
}

@Test func headlessRejectsInvalidRequestsAndPreservesDestinationOnFailure() throws {
    let engine = HeadlessEngine()
    do {
        _ = try engine.render(.init(source: "x", output: .png(.kaTeXFonts, pixelsPerPoint: 0)))
        Issue.record("Invalid raster scale succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .request) }
    do {
        _ = try engine.render(.init(source: #"\frac{"#, output: .pdf(.kaTeXFonts)))
        Issue.record("Malformed source succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source && !failure.diagnostics.isEmpty) }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("result.pdf")
    try Data("original".utf8).write(to: file)
    #expect(throws: HeadlessFailure.self) { try engine.write(.init(source: #"\frac{"#, output: .pdf(.kaTeXFonts)), to: file) }
    #expect(try Data(contentsOf: file) == Data("original".utf8))
    _ = try engine.write(.init(source: "x", output: .pdf(.kaTeXFonts)), to: file)
    #expect(CGDataProvider(data: try Data(contentsOf: file) as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let png = directory.appendingPathComponent("result.png")
    _ = try engine.write(.init(source: "x", output: .png(.openType, pixelsPerPoint: 2)), to: png)
    #expect(CGImageSourceCreateWithURL(png as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } != nil)
}

@Test func headlessReportsBlankAdvanceAndBoundedRasterFailures() throws {
    let engine = HeadlessEngine()
    let blank = try engine.render(.init(source: #"\text{ }"#, input: .mixedText, output: .pdf(.kaTeXFonts)))
    #expect((blank.metrics?.advance.value ?? 0) > 0)
    #expect(blank.metrics?.inkBounds.width.value == 0)
    do {
        _ = try engine.render(.init(source: "x", output: .png(.kaTeXFonts, pixelsPerPoint: 8), maxPixels: 1))
        Issue.record("Pixel bound was bypassed")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .output) }
    do {
        _ = try engine.render(.init(source: #"\frac{x}{y}"#, output: .presentationMathML,
                                    budgets: .init(tokens: 1)))
        Issue.record("Source token budget was bypassed")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    let recovery = try engine.render(.init(source: "x", output: .presentationMathML))
    #expect(!recovery.data.isEmpty)
}

@Test func headlessMixedFractionStyledAccentRendersInOneRequest() throws {
    let source = #"\text{rate \textbf{fast} \'{a} $\frac{x}{y}$}"#
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        let result = try HeadlessEngine().render(.init(source: source, input: .mixedText, output: .pdf(backend)))
        #expect(result.sourceDocument.text == source)
        #expect(CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
        let png = try HeadlessEngine().render(.init(source: source, input: .mixedText, output: .png(backend, pixelsPerPoint: 2)))
        let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
        #expect(png.metrics == result.metrics && png.sourceDocument.text == source)
    }
    let mathML = try HeadlessEngine().render(.init(source: source, input: .mixedText, output: .presentationMathML))
    let xml = String(decoding: mathML.data, as: UTF8.self)
    #expect(xml.contains("<mfrac") && xml.contains("<mover") && xml.contains("<mtext"))
}

@Test func headlessBlankTextBehavesExplicitlyOnBothBackends() throws {
    for backend in [HeadlessBackend.kaTeXFonts, .openType] {
        let result = try HeadlessEngine().render(.init(source: #"\text{ }"#, input: .mixedText, output: .png(backend, pixelsPerPoint: 2)))
        #expect((result.metrics?.advance.value ?? 0) > 0)
        #expect(result.metrics?.inkBounds.width.value == 0 && result.metrics?.inkBounds.height.value == 0)
        let blank = try HeadlessEngine().render(.init(source: #"\text{}"#, input: .mixedText, output: .pdf(backend)))
        #expect(blank.metrics?.advance.value == 0)
        do {
            _ = try HeadlessEngine().render(.init(source: #"\text{}"#, input: .mixedText, output: .pdf(backend), padding: 0))
            Issue.record("Zero-sized frame should fail explicitly")
        } catch let failure as HeadlessFailure { #expect(failure.stage == .output) }
    }
}

@Test func headlessCancelledTaskStopsBeforeOpeningResources() async throws {
    let (ready, signal) = AsyncStream<CheckedContinuation<Void, Never>>.makeStream()
    let task = Task.detached {
        await withCheckedContinuation { (release: CheckedContinuation<Void, Never>) in signal.yield(release) }
        return try HeadlessEngine().render(.init(source: "x", output: .pdf(.kaTeXFonts)))
    }
    var iterator = ready.makeAsyncIterator()
    let next = await iterator.next()
    let release = try #require(next)
    task.cancel(); release.resume(); signal.finish()
    do { _ = try await task.value; Issue.record("Cancelled request succeeded") }
    catch let failure as HeadlessFailure { #expect(failure.stage == .cancelled) }
}

@Test func headlessPNGHonorsTransparentAndOpaqueBackgrounds() throws {
    let engine = HeadlessEngine()
    func pixels(_ color: HeadlessColor) throws -> [UInt8] {
        let result = try engine.render(.init(source: #"\text{ }"#, input: .mixedText,
            output: .png(.kaTeXFonts, pixelsPerPoint: 1), background: color))
        let image = try #require(CGImageSourceCreateWithData(result.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let success = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                      bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)); return true
        }
        #expect(success)
        return bytes
    }
    #expect(try pixels(.clear).allSatisfy { $0 == 0 })
    #expect(try pixels(.init(red: 1, green: 1, blue: 1)).allSatisfy { $0 == 255 })
    do {
        _ = try engine.render(.init(source: "x", output: .pdf(.kaTeXFonts), background: .init(red: 1, green: 1, blue: 1)))
        Issue.record("Unsupported PDF background was silently ignored")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .request) }
}

@Test func headlessMissingOrChangedSuppliedResourcesNeverFallBack() throws {
    for font in [nil, Data("not a font".utf8)] as [Data?] {
        let engine = HeadlessEngine(openTypeResources: .supplied(.init(math: font)))
        do {
            _ = try engine.render(.init(source: "x", output: .pdf(.openType)))
            Issue.record("Missing or changed supplied font was silently replaced")
        } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
        let independent = try engine.render(.init(source: "x", output: .presentationMathML))
        #expect(!independent.data.isEmpty)
    }
}

@Test func headlessAcceptsOnlyExactSuppliedMathFontAndRequiresTextFaces() throws {
    let math = try OpenTypeMathResources.stixW24Data()
    let engine = HeadlessEngine(openTypeResources: .supplied(.init(math: math)))
    let supplied = try engine.render(.init(source: "x", output: .pdf(.openType)))
    let packaged = try HeadlessEngine().render(.init(source: "x", output: .pdf(.openType)))
    #expect(supplied.fontResources == packaged.fontResources)
    do {
        _ = try engine.render(.init(source: #"\text{a}"#, input: .mixedText, output: .pdf(.openType)))
        Issue.record("Missing supplied text faces were silently replaced")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
}

@Test func headlessRecordsExactMixedSliceEvidenceWhenRequested() throws {
    let directory = ProcessInfo.processInfo.environment["RHOE_S1_ARTIFACT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    let source = #"\text{rate \textbf{fast} \'{a} $\frac{x}{y}$}"#
    let engine = HeadlessEngine()
    var rows: [[String: Any]] = []
    let requests: [(String, HeadlessOutput)] = [
        ("katex.pdf", .pdf(.kaTeXFonts)), ("opentype.pdf", .pdf(.openType)),
        ("katex.png", .png(.kaTeXFonts, pixelsPerPoint: 2)), ("opentype.png", .png(.openType, pixelsPerPoint: 2)),
        ("formula.mathml", .presentationMathML)
    ]
    for (name, output) in requests {
        let result = try engine.render(.init(source: source, documentID: "s1-mixed", revision: 1,
                                             input: .mixedText, output: output))
        #expect(!result.data.isEmpty && result.sourceDocument.text == source)
        if let directory {
            try result.data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
            if name == "formula.mathml", let css = result.stylesheet {
                try Data(css.utf8).write(to: directory.appendingPathComponent("formula.css"), options: .withoutOverwriting)
            }
        }
        let fonts: [[String: Any]] = result.fontResources.map {
            ["id": $0.id.rawValue, "sha256": $0.binarySHA256.hex, "postScriptName": $0.postScriptName, "faceIndex": $0.faceIndex]
        }
        rows.append(["file": name, "bytes": result.data.count, "sourceProfile": result.sourceProfile.rawValue,
                     "source": result.sourceDocument.text, "documentID": result.sourceDocument.key.documentID,
                     "revision": result.sourceDocument.key.revision, "registry": result.registry.revision,
                     "registrySHA256": result.registry.digest.hex, "compiler": result.compilerProducer,
                     "layoutProfile": result.layoutProfile?.rawValue as Any? ?? NSNull(),
                     "layoutProducer": result.layoutProducer.map { String(describing: $0) } as Any? ?? NSNull(),
                     "renderer": result.rendererRevision as Any? ?? NSNull(),
                     "mathMLTarget": result.mathMLTarget?.rawValue as Any? ?? NSNull(),
                     "mathMLProducer": result.mathMLProducer as Any? ?? NSNull(), "fonts": fonts])
    }
    let data = try JSONSerialization.data(withJSONObject: ["kind": "S1.HeadlessActualMixedSlice.v1", "rows": rows], options: [.prettyPrinted, .sortedKeys])
    if let directory { try data.write(to: directory.appendingPathComponent("metadata.json"), options: .withoutOverwriting) }
}

@Test func headlessExplicitMacroStructuresRenderBothBackendsAndMathML() throws {
    let inputs = [("unbraced", #"\def\a{xy}\frac\a b"#, "<mfrac"),
                  ("indexed-root", #"\def\r#1{\sqrt[3]{#1}}\r{x}"#, "<mroot")]
    let engine = HeadlessEngine()
    let outputDirectory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_HEADLESS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    for (name, source, element) in inputs {
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let request = HeadlessRequest(source: source, documentID: "headless-macro-" + name, revision: 1,
                                          input: .macroStructuresV2, output: .pdf(backend))
            let pdf = try engine.render(request)
            #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
            #expect(pdf.compilerProducer == MacroCompilationContract.structuresV2CompilerProducer)
            #expect(pdf.layoutProfile == (backend == .kaTeXFonts ? .rhoeTeXMacroStructuresV2 : .openTypeMacroStructuresV2))
            #expect(pdf.layoutProducer == .layoutEngine(revision: backend == .kaTeXFonts
                ? "RC1.S2.C.katex.macro.structures.v2" : "RC1.S2.C.opentype-layout.macro.structures.v2"))
            #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            let png = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                               input: .macroStructuresV2, output: .png(backend, pixelsPerPoint: 2)))
            let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
            #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
            if let outputDirectory {
                let label = backend == .kaTeXFonts ? "katex" : "opentype"
                try pdf.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".pdf"), options: .withoutOverwriting)
                try png.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".png"), options: .withoutOverwriting)
            }
        }
        let mathML = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                              input: .macroStructuresV2, output: .presentationMathML))
        #expect(String(decoding: mathML.data, as: UTF8.self).contains(element))
        #expect(mathML.mathMLTarget == .presentationW23)
        #expect(mathML.mathMLProducer == "RC1.S2.presentation.macro.structures.v2")
        if let outputDirectory {
            try mathML.data.write(to: outputDirectory.appendingPathComponent(name + ".mathml"), options: .withoutOverwriting)
            try Data((mathML.stylesheet ?? "").utf8).write(to: outputDirectory.appendingPathComponent(name + ".css"), options: .withoutOverwriting)
        }
    }
    do {
        _ = try engine.render(.init(source: #"\sqrt[3]"#, input: .macroStructuresV2, output: .presentationMathML))
        Issue.record("Incomplete macro root unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    let recovered = try engine.render(.init(source: "x+1", input: .macroStructuresV2, output: .presentationMathML))
    #expect(!recovered.data.isEmpty)
    do {
        _ = try engine.render(.init(source: inputs[0].1, input: .math, output: .presentationMathML))
        Issue.record("Frozen default math route unexpectedly accepted a user macro")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        let missing = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        _ = try missing.render(.init(source: inputs[0].1, input: .macroStructuresV2, output: .pdf(.openType)))
        Issue.record("Missing STIX font unexpectedly succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
}

@Test func headlessExplicitMacroDefinitionsRenderBothBackendsAndMathML() throws {
    let inputs = [("newcommand", #"\newcommand{\f}[1]{#1^2}\f{x}"#, "<msup"),
                  ("renewcommand", #"\newcommand{\f}{x}\renewcommand{\f}{y}\f"#, ">y</mi>"),
                  ("edef", #"\def\a{x}\edef\f{\a}\def\a{y}\f"#, ">x</mi>")]
    let engine = HeadlessEngine()
    let outputDirectory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_DEFINITIONS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    for (name, source, element) in inputs {
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let request = HeadlessRequest(source: source, documentID: "headless-macro-" + name, revision: 1,
                                          input: .macroDefinitionsV1, output: .pdf(backend))
            let pdf = try engine.render(request)
            #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
            #expect(pdf.compilerProducer == MacroCompilationContract.definitionsCompilerProducer)
            #expect(pdf.layoutProfile == (backend == .kaTeXFonts ? .rhoeTeXMacroDefinitionsV1 : .openTypeMacroDefinitionsV1))
            #expect(pdf.layoutProducer == .layoutEngine(revision: backend == .kaTeXFonts
                ? "RC1.S2.C.katex.macro.definitions.v1" : "RC1.S2.C.opentype-layout.macro.definitions.v1"))
            #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            let png = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                               input: .macroDefinitionsV1, output: .png(backend, pixelsPerPoint: 2)))
            let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
            #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
            if let outputDirectory {
                let label = backend == .kaTeXFonts ? "katex" : "opentype"
                try pdf.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".pdf"), options: .withoutOverwriting)
                try png.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".png"), options: .withoutOverwriting)
            }
        }
        let mathML = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                              input: .macroDefinitionsV1, output: .presentationMathML))
        #expect(String(decoding: mathML.data, as: UTF8.self).contains(element))
        #expect(mathML.mathMLTarget == .presentationW23)
        #expect(mathML.mathMLProducer == "RC1.S2.presentation.macro.definitions.v1")
        if let outputDirectory {
            try mathML.data.write(to: outputDirectory.appendingPathComponent(name + ".mathml"), options: .withoutOverwriting)
            try Data((mathML.stylesheet ?? "").utf8).write(to: outputDirectory.appendingPathComponent(name + ".css"), options: .withoutOverwriting)
        }
    }
    do {
        _ = try engine.render(.init(source: #"\sqrt[3]"#, input: .macroDefinitionsV1, output: .presentationMathML))
        Issue.record("Incomplete macro root unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    let recovered = try engine.render(.init(source: "x+1", input: .macroDefinitionsV1, output: .presentationMathML))
    #expect(!recovered.data.isEmpty)
    do {
        _ = try engine.render(.init(source: inputs[0].1, input: .math, output: .presentationMathML))
        Issue.record("Frozen default math route unexpectedly accepted a user macro")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        let missing = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        _ = try missing.render(.init(source: inputs[0].1, input: .macroDefinitionsV1, output: .pdf(.openType)))
        Issue.record("Missing STIX font unexpectedly succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
}

@Test func headlessMacroExpansionV2RendersBothBackendsAndMathML() throws {
    let inputs = [("fraction", #"\edef\f{\frac{x}{y}}\f"#, "<mfrac"),
                  ("noexpand", #"\def\a{x}\edef\f{\noexpand\a}\def\a{y}\f"#, ">y</mi>"),
                  ("arity-ten", #"\newcommand{\f}[10]{#1}\f1234567890"#, ">1</mn>")]
    let engine = HeadlessEngine()
    let outputDirectory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_EXPANSION_V2_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    for (name, source, element) in inputs {
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let request = HeadlessRequest(source: source, documentID: "headless-macro-" + name, revision: 1,
                                          input: .macroDefinitionsV2, output: .pdf(backend))
            let pdf = try engine.render(request)
            #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
            #expect(pdf.compilerProducer == MacroCompilationContract.definitionsV2CompilerProducer)
            #expect(pdf.layoutProfile == (backend == .kaTeXFonts ? .rhoeTeXMacroDefinitionsV2 : .openTypeMacroDefinitionsV2))
            #expect(pdf.layoutProducer == .layoutEngine(revision: backend == .kaTeXFonts
                ? "RC1.S2.C.katex.macro.definitions.v2" : "RC1.S2.C.opentype-layout.macro.definitions.v2"))
            #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            let png = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                               input: .macroDefinitionsV2, output: .png(backend, pixelsPerPoint: 2)))
            let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
            #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
            if let outputDirectory {
                let label = backend == .kaTeXFonts ? "katex" : "opentype"
                try pdf.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".pdf"), options: .withoutOverwriting)
                try png.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".png"), options: .withoutOverwriting)
            }
        }
        let mathML = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                              input: .macroDefinitionsV2, output: .presentationMathML))
        #expect(String(decoding: mathML.data, as: UTF8.self).contains(element))
        #expect(mathML.mathMLTarget == .presentationW23)
        #expect(mathML.mathMLProducer == "RC1.S2.presentation.macro.definitions.v2")
        if let outputDirectory {
            try mathML.data.write(to: outputDirectory.appendingPathComponent(name + ".mathml"), options: .withoutOverwriting)
            try Data((mathML.stylesheet ?? "").utf8).write(to: outputDirectory.appendingPathComponent(name + ".css"), options: .withoutOverwriting)
        }
    }
    do {
        _ = try engine.render(.init(source: #"\sqrt[3]"#, input: .macroDefinitionsV2, output: .presentationMathML))
        Issue.record("Incomplete macro root unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    let recovered = try engine.render(.init(source: "x+1", input: .macroDefinitionsV2, output: .presentationMathML))
    #expect(!recovered.data.isEmpty)
    do {
        _ = try engine.render(.init(source: inputs[0].1, input: .math, output: .presentationMathML))
        Issue.record("Frozen default math route unexpectedly accepted a user macro")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        let missing = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        _ = try missing.render(.init(source: inputs[0].1, input: .macroDefinitionsV2, output: .pdf(.openType)))
        Issue.record("Missing STIX font unexpectedly succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
}

@Test func headlessSelectedBuiltinsRenderBothBackendsAndMathML() throws {
    let inputs = [("choice", #"\TextOrMath{q}{\frac{x}{y}}"#, "<mfrac"),
                  ("first", #"\@firstoftwo{x}{y}"#, ">x</mi>"),
                  ("expandafter", #"\def\a{\b}\def\b{x}\expandafter\def\a{y}\b"#, ">y</mi>")]
    let engine = HeadlessEngine()
    let outputDirectory = ProcessInfo.processInfo.environment["RHOE_S2_MACRO_BUILTINS_V1_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    for (name, source, element) in inputs {
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let request = HeadlessRequest(source: source, documentID: "headless-macro-" + name, revision: 1,
                                          input: .macroBuiltinsV1, output: .pdf(backend))
            let pdf = try engine.render(request)
            #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
            #expect(pdf.compilerProducer == MacroCompilationContract.builtinsCompilerProducer)
            #expect(pdf.layoutProfile == (backend == .kaTeXFonts ? .rhoeTeXMacroBuiltinsV1 : .openTypeMacroBuiltinsV1))
            #expect(pdf.layoutProducer == .layoutEngine(revision: backend == .kaTeXFonts
                ? "RC1.S2.C.katex.macro.builtins.v1" : "RC1.S2.C.opentype-layout.macro.builtins.v1"))
            #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            let png = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                               input: .macroBuiltinsV1, output: .png(backend, pixelsPerPoint: 2)))
            let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
            #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
            if let outputDirectory {
                let label = backend == .kaTeXFonts ? "katex" : "opentype"
                try pdf.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".pdf"), options: .withoutOverwriting)
                try png.data.write(to: outputDirectory.appendingPathComponent(name + "-" + label + ".png"), options: .withoutOverwriting)
            }
        }
        let mathML = try engine.render(.init(source: source, documentID: "headless-macro-" + name, revision: 1,
                                              input: .macroBuiltinsV1, output: .presentationMathML))
        #expect(String(decoding: mathML.data, as: UTF8.self).contains(element))
        #expect(mathML.mathMLTarget == .presentationW23)
        #expect(mathML.mathMLProducer == "RC1.S2.presentation.macro.builtins.v1")
        if let outputDirectory {
            try mathML.data.write(to: outputDirectory.appendingPathComponent(name + ".mathml"), options: .withoutOverwriting)
            try Data((mathML.stylesheet ?? "").utf8).write(to: outputDirectory.appendingPathComponent(name + ".css"), options: .withoutOverwriting)
        }
    }
    do {
        _ = try engine.render(.init(source: #"\sqrt[3]"#, input: .macroBuiltinsV1, output: .presentationMathML))
        Issue.record("Incomplete macro root unexpectedly compiled")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    let recovered = try engine.render(.init(source: "x+1", input: .macroBuiltinsV1, output: .presentationMathML))
    #expect(!recovered.data.isEmpty)
    do {
        _ = try engine.render(.init(source: inputs[0].1, input: .math, output: .presentationMathML))
        Issue.record("Frozen default math route unexpectedly accepted a user macro")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .source) }
    do {
        let missing = HeadlessEngine(openTypeResources: .supplied(.init(math: nil)))
        _ = try missing.render(.init(source: inputs[0].1, input: .macroBuiltinsV1, output: .pdf(.openType)))
        Issue.record("Missing STIX font unexpectedly succeeded")
    } catch let failure as HeadlessFailure { #expect(failure.stage == .resources) }
}
