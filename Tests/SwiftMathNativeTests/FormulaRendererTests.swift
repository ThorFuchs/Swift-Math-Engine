import Foundation
import CoreGraphics
import CoreText
import Darwin
import ImageIO
import Testing
@testable import SwiftMathNative
import SwiftMathModel
import SwiftMathNativeContracts
import SwiftMathOpenTypeResources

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

@Test func headlessUnicodeTextWithFractionsAndEmptyText() throws {
    let source = #"\text{é ü £ $\frac{x}{y}$}"#
    let engine = FormulaRenderer()
    let pdf = try engine.render(.init(tex: source, output: .pdf(.stixTwo), documentID: "s2-unicode-composition", revision: 1))
    let png = try engine.render(.init(tex: source, output: .png(.stixTwo, pixelsPerPoint: 2), documentID: "s2-unicode-composition", revision: 1))
    let mathML = try engine.render(.init(tex: source, output: .presentationMathML(), documentID: "s2-unicode-composition", revision: 1))
    #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
    #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
    #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
    let markup = String(decoding: mathML.data, as: UTF8.self)
    #expect(markup.contains("<mfrac") && markup.contains("é") && markup.contains("ü"))
    #expect(mathML.compilerProducer == pdf.compilerProducer)
    let blank = try engine.render(.init(tex: #"\text{ }"#, output: .pdf(.stixTwo)))
    #expect((blank.metrics?.advance.value ?? 0) > 0 && blank.metrics?.inkBounds.width.value == 0)
    let empty = try engine.render(.init(tex: #"\text{}"#, output: .pdf(.stixTwo)))
    #expect(empty.metrics?.advance.value == 0)
    do {
        _ = try engine.render(.init(tex: #"\text{}"#, output: .pdf(.stixTwo), padding: 0))
        Issue.record("A zero-size output frame unexpectedly succeeded")
    } catch let failure as FormulaFailure { #expect(failure.stage == .output) }
    // The one grammar reads a barless fraction inside text as well.
    #expect(CGDataProvider(data: try engine.render(.init(tex: #"\text{é $\binom{x}{y}$}"#, output: .pdf(.stixTwo))).data as CFData)
        .flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    if let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/composition" }) {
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

@Test func headlessUnicodeTextOnOpenTypeAndMathML() throws {
    let source = #"\text{é ü £ $x$}"#
    let engine = FormulaRenderer()
    let pdf = try engine.render(.init(tex: source, output: .pdf(.stixTwo), documentID: "s2-unicode", revision: 1))
    #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
    #expect(pdf.font == .stixTwo && !pdf.fontResources.isEmpty)
    #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let png = try engine.render(.init(tex: source, output: .png(.stixTwo, pixelsPerPoint: 2)))
    let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
    #expect(pdf.metrics == png.metrics)
    let mathML = try engine.render(.init(tex: source, output: .presentationMathML()))
    let xml = String(decoding: mathML.data, as: UTF8.self)
    for scalar in ["é", "ü", "£", "x"] { #expect(xml.contains(scalar)) }
    #expect(mathML.compilerProducer == pdf.compilerProducer)
    if let path = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/unicode" }) {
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
    let alpha = try engine.render(.init(tex: #"\text{α}"#, output: .pdf(.stixTwo)))
    #expect(CGDataProvider(data: alpha.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    // A character the fonts lack is drawn with an installed font, or fails
    // when the fallback is disabled.
    _ = try engine.render(.init(tex: #"\text{Ж}"#, output: .presentationMathML()))
    for font in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
        let drawn = try engine.render(.init(tex: #"\text{Ж}"#, output: .pdf(font)))
        #expect(drawn.fontResources.contains { $0.id.rawValue.hasPrefix("system/") })
        do {
            _ = try FormulaRenderer(textFallback: .disabled).render(.init(tex: #"\text{Ж}"#, output: .pdf(font)))
            Issue.record("Disabled fallback drew a missing character")
        } catch let failure as FormulaFailure { #expect(failure.stage == .layout) }
    }
}

@Test func headlessRealDrawingFailureClosesAndDoesNotPublish() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        for png in [false, true] {
            for existing in [false, true] {
                let fault = DrawingFault()
                let engine = FormulaRenderer(testHooks: .init(wrapDrawingFonts: { FaultingDrawingFonts($0, fault) },
                    ownerClosed: { fault.recordClose($0) }))
                let destination = directory.appendingPathComponent(UUID().uuidString)
                let original = Data("original".utf8)
                if existing { try original.write(to: destination) }
                let output: OutputFormat = png ? .png(backend, pixelsPerPoint: 2) : .pdf(backend)
                do {
                    _ = try engine.write(.init(source: "x", output: output), to: destination)
                    Issue.record("Injected drawing failure succeeded")
                } catch let failure as FormulaFailure {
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
    let engine = FormulaRenderer()
    let request = RenderRequest(source: "x", output: .pdf(.kaTeXFonts))
    do {
        _ = try engine.write(request, to: parentFile.appendingPathComponent("child"))
        Issue.record("Writing through a regular file succeeded")
    } catch let failure as FormulaFailure { #expect(failure.stage == .output) }
    #expect(try Data(contentsOf: parentFile) == original)
    let recovered = try engine.write(request, to: directory.appendingPathComponent("recovered.pdf"))
    #expect(!recovered.data.isEmpty)
}

@Test func headlessInlineDisplayAndRepeatedResults() throws {
    let engine = FormulaRenderer()
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        for mode in [MathMode.inline, .display] {
            let request = RenderRequest(source: #"\frac{x}{y}"#, mode: mode, output: .pdf(backend))
            let first = try engine.render(request), second = try engine.render(request)
            #expect(first.sourceDocument == second.sourceDocument && first.registry == second.registry)
            #expect(first.fontResources == second.fontResources && first.metrics == second.metrics)
            #expect(CGDataProvider(data: first.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            #expect(CGDataProvider(data: second.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
        }
    }
    #expect(!(try engine.render(.init(tex: #"\text{x}"#, mode: .display, output: .presentationMathML()))).data.isEmpty)
}

@Test func headlessDrawBudgetPropagatesAndRecovers() throws {
    let engine = FormulaRenderer()
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        do {
            _ = try engine.render(.init(source: #"\frac{12}{3}"#, output: .pdf(backend), budgets: .init(drawOperations: 1)))
            Issue.record("Draw budget was bypassed")
        } catch let failure as FormulaFailure {
            #expect([FormulaFailure.Stage.source, .layout].contains(failure.stage))
        }
        #expect(!(try engine.render(.init(source: "x", output: .pdf(backend))).data.isEmpty))
    }
}

private func onOwnThread<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
        Thread { continuation.resume(returning: body()) }.start()
    }
}

@Test func headlessConcurrentRequestsUseIndependentOwners() async throws {
    let gate = ConcurrentPublicationGate()
    let engine = FormulaRenderer(testHooks: .init(beforePublication: { gate.rendezvous() }))
    try await withThrowingTaskGroup(of: RenderResult?.self) { group in
        for index in 0..<4 {
            group.addTask {
                let backend: MathFont = index.isMultiple(of: 2) ? .kaTeXFonts : .stixTwo
                let invalid = index == 3
                let request = RenderRequest(source: invalid ? #"\frac{"# : #"\frac{x}{y}"#,
                                              documentID: invalid ? "concurrent-invalid" : "concurrent-\(index)", output: .pdf(backend))
                // The gate blocks each render until three arrive. Blocking threads of
                // the cooperative pool can starve the third request on a two-core
                // runner, so every render gets its own thread.
                let outcome = await onOwnThread { Result { try engine.render(request) } }
                if invalid {
                    switch outcome {
                    case .success: Issue.record("Concurrent invalid request unexpectedly succeeded")
                    case .failure(let error):
                        let failure = error as? FormulaFailure
                        #expect(failure?.stage == .source && failure?.diagnostics.isEmpty == false)
                    }
                    return nil
                }
                return try outcome.get()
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
        let hooks = RendererTestHooks(beforePublication: {
            signal.yield(())
            _ = release.wait(timeout: .now() + 15)
        }, ownerClosed: { fault.recordClose($0) })
        let engine = FormulaRenderer(testHooks: hooks)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("result")
        let original = Data("original".utf8)
        try original.write(to: destination)
        let output: OutputFormat = mathML ? .presentationMathML() : .pdf(.kaTeXFonts)
        let task = Task.detached { try engine.write(.init(source: "x", output: output), to: destination) }
        var iterator = ready.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel(); release.signal(); signal.finish()
        do { _ = try await task.value; Issue.record("Cancelled request succeeded") }
        catch let failure as FormulaFailure { #expect(failure.stage == .cancelled) }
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
            throw FormulaFailure(.layout, "original layout failure")
        }, close: {
            closes += 1
            throw CleanupProblem.failed
        })
        Issue.record("Expected both failures to be reported")
    } catch let failure as FormulaFailure {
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
    } catch let failure as FormulaFailure {
        #expect(failure.stage == .resources)
    }
    #expect(closes == 1)
}

@Test func headlessFractionProducesPDFPNGAndPresentationFromBothBackends() throws {
    let engine = FormulaRenderer()
    let text = #"\frac{x+1}{y}"#
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        let pdf = try engine.render(.init(source: text, output: .pdf(backend)))
        #expect(pdf.mediaType == "application/pdf")
        #expect(pdf.sourceDocument.text == text && pdf.font == backend)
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
    let mathML = try engine.render(.init(source: text, output: .presentationMathML()))
    #expect(mathML.mediaType == "application/mathml+xml")
    #expect(mathML.mathMLTarget?.rawValue == "urn:swiftmath:mathml-presentation:v1")
    #expect(String(decoding: mathML.data, as: UTF8.self).contains("<mfrac"))
    #expect(mathML.metrics == nil && mathML.viewport == nil)
}

@Test func headlessStyledTextWithMathAndAccentOnBothBackendsAndMathML() throws {
    let engine = FormulaRenderer()
    let source = #"\text{speed \textbf{fast} $x$ \'{a}}"#
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        let result = try engine.render(.init(tex: source, output: .pdf(backend)))
        #expect(!result.fontResources.isEmpty)
        #expect(CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    }
    let result = try engine.render(.init(tex: source, output: .presentationMathML()))
    let xml = String(decoding: result.data, as: UTF8.self)
    #expect(xml.contains("<mover") && xml.contains("<mtext"))
    #expect(result.mathMLTarget?.rawValue == "urn:swiftmath:mathml-presentation:v1")
}

@Test func headlessRejectsInvalidRequestsAndPreservesDestinationOnFailure() throws {
    let engine = FormulaRenderer()
    do {
        _ = try engine.render(.init(source: "x", output: .png(.kaTeXFonts, pixelsPerPoint: 0)))
        Issue.record("Invalid raster scale succeeded")
    } catch let failure as FormulaFailure { #expect(failure.stage == .request) }
    do {
        _ = try engine.render(.init(source: #"\frac{"#, output: .pdf(.kaTeXFonts)))
        Issue.record("Malformed source succeeded")
    } catch let failure as FormulaFailure { #expect(failure.stage == .source && !failure.diagnostics.isEmpty) }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("result.pdf")
    try Data("original".utf8).write(to: file)
    #expect(throws: FormulaFailure.self) { try engine.write(.init(source: #"\frac{"#, output: .pdf(.kaTeXFonts)), to: file) }
    #expect(try Data(contentsOf: file) == Data("original".utf8))
    _ = try engine.write(.init(source: "x", output: .pdf(.kaTeXFonts)), to: file)
    #expect(CGDataProvider(data: try Data(contentsOf: file) as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
    let png = directory.appendingPathComponent("result.png")
    _ = try engine.write(.init(source: "x", output: .png(.stixTwo, pixelsPerPoint: 2)), to: png)
    #expect(CGImageSourceCreateWithURL(png as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } != nil)
}

@Test func headlessReportsBlankAdvanceAndBoundedRasterFailures() throws {
    let engine = FormulaRenderer()
    let blank = try engine.render(.init(tex: #"\text{ }"#, output: .pdf(.kaTeXFonts)))
    #expect((blank.metrics?.advance.value ?? 0) > 0)
    #expect(blank.metrics?.inkBounds.width.value == 0)
    do {
        _ = try engine.render(.init(source: "x", output: .png(.kaTeXFonts, pixelsPerPoint: 8), maxPixels: 1))
        Issue.record("Pixel bound was bypassed")
    } catch let failure as FormulaFailure { #expect(failure.stage == .output) }
    do {
        _ = try engine.render(.init(source: #"\frac{x}{y}"#, output: .presentationMathML(),
                                    budgets: .init(tokens: 1)))
        Issue.record("Source token budget was bypassed")
    } catch let failure as FormulaFailure { #expect(failure.stage == .source) }
    let recovery = try engine.render(.init(source: "x", output: .presentationMathML()))
    #expect(!recovery.data.isEmpty)
}

@Test func headlessMixedFractionStyledAccentRendersInOneRequest() throws {
    let source = #"\text{rate \textbf{fast} \'{a} $\frac{x}{y}$}"#
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        let result = try FormulaRenderer().render(.init(tex: source, output: .pdf(backend)))
        #expect(result.sourceDocument.text == source)
        #expect(CGDataProvider(data: result.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
        let png = try FormulaRenderer().render(.init(tex: source, output: .png(backend, pixelsPerPoint: 2)))
        let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
        #expect(png.metrics == result.metrics && png.sourceDocument.text == source)
    }
    let mathML = try FormulaRenderer().render(.init(tex: source, output: .presentationMathML()))
    let xml = String(decoding: mathML.data, as: UTF8.self)
    #expect(xml.contains("<mfrac") && xml.contains("<mover") && xml.contains("<mtext"))
}

@Test func headlessBlankTextBehavesExplicitlyOnBothBackends() throws {
    for backend in [MathFont.kaTeXFonts, .stixTwo] {
        let result = try FormulaRenderer().render(.init(tex: #"\text{ }"#, output: .png(backend, pixelsPerPoint: 2)))
        #expect((result.metrics?.advance.value ?? 0) > 0)
        #expect(result.metrics?.inkBounds.width.value == 0 && result.metrics?.inkBounds.height.value == 0)
        let blank = try FormulaRenderer().render(.init(tex: #"\text{}"#, output: .pdf(backend)))
        #expect(blank.metrics?.advance.value == 0)
        do {
            _ = try FormulaRenderer().render(.init(tex: #"\text{}"#, output: .pdf(backend), padding: 0))
            Issue.record("Zero-sized frame should fail explicitly")
        } catch let failure as FormulaFailure { #expect(failure.stage == .output) }
    }
}

@Test func headlessCancelledTaskStopsBeforeOpeningResources() async throws {
    let (ready, signal) = AsyncStream<CheckedContinuation<Void, Never>>.makeStream()
    let task = Task.detached {
        await withCheckedContinuation { (release: CheckedContinuation<Void, Never>) in signal.yield(release) }
        return try FormulaRenderer().render(.init(source: "x", output: .pdf(.kaTeXFonts)))
    }
    var iterator = ready.makeAsyncIterator()
    let next = await iterator.next()
    let release = try #require(next)
    task.cancel(); release.resume(); signal.finish()
    do { _ = try await task.value; Issue.record("Cancelled request succeeded") }
    catch let failure as FormulaFailure { #expect(failure.stage == .cancelled) }
}

@Test func headlessPNGHonorsTransparentAndOpaqueBackgrounds() throws {
    let engine = FormulaRenderer()
    func pixels(_ color: RGBAColor) throws -> [UInt8] {
        let result = try engine.render(.init(tex: #"\text{ }"#,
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
    } catch let failure as FormulaFailure { #expect(failure.stage == .request) }
}

@Test func headlessMissingOrChangedSuppliedResourcesNeverFallBack() throws {
    for font in [nil, Data("not a font".utf8)] as [Data?] {
        let engine = FormulaRenderer(fontResources: .supplied(.init(math: font)))
        do {
            _ = try engine.render(.init(source: "x", output: .pdf(.stixTwo)))
            Issue.record("Missing or changed supplied font was silently replaced")
        } catch let failure as FormulaFailure { #expect(failure.stage == .resources) }
        let independent = try engine.render(.init(source: "x", output: .presentationMathML()))
        #expect(!independent.data.isEmpty)
    }
}

@Test func headlessAcceptsOnlyExactSuppliedMathFontAndRequiresTextFaces() throws {
    let math = try OpenTypeMathResources.mathData(.stixTwo)
    let engine = FormulaRenderer(fontResources: .supplied(.init(math: math)))
    let supplied = try engine.render(.init(source: "x", output: .pdf(.stixTwo)))
    let packaged = try FormulaRenderer().render(.init(source: "x", output: .pdf(.stixTwo)))
    #expect(supplied.fontResources == packaged.fontResources)
    do {
        _ = try engine.render(.init(tex: #"\text{a}"#, output: .pdf(.stixTwo)))
        Issue.record("Missing supplied text faces were silently replaced")
    } catch let failure as FormulaFailure { #expect(failure.stage == .resources) }
}

@Test func headlessRecordsExactMixedSliceEvidenceWhenRequested() throws {
    let directory = ProcessInfo.processInfo.environment["SWIFT_MATH_TEST_OUTPUT"].map({ $0 + "/renderer" }).map { URL(fileURLWithPath: $0, isDirectory: true) }
    let source = #"\text{rate \textbf{fast} \'{a} $\frac{x}{y}$}"#
    let engine = FormulaRenderer()
    var rows: [[String: Any]] = []
    let requests: [(String, OutputFormat)] = [
        ("katex.pdf", .pdf(.kaTeXFonts)), ("opentype.pdf", .pdf(.stixTwo)),
        ("katex.png", .png(.kaTeXFonts, pixelsPerPoint: 2)), ("opentype.png", .png(.stixTwo, pixelsPerPoint: 2)),
        ("formula.mathml", .presentationMathML())
    ]
    for (name, output) in requests {
        let result = try engine.render(.init(tex: source, output: output, documentID: "s1-mixed", revision: 1))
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
    let data = try JSONSerialization.data(withJSONObject: ["kind": "S1.RendererActualMixedSlice.v1", "rows": rows], options: [.prettyPrinted, .sortedKeys])
    if let directory { try data.write(to: directory.appendingPathComponent("metadata.json"), options: .withoutOverwriting) }
}

/// Macro expansion runs before parsing (ADR 0001).
@Test func headlessUserMacrosRenderOnBothBackendsAndMathML() throws {
    let inputs = [("unbraced", #"\def\a{xy}\frac\a b"#, "<mfrac"),
                  ("indexed-root", #"\def\r#1{\sqrt[3]{#1}}\r{x}"#, "<mroot"),
                  ("newcommand", #"\newcommand{\f}[1]{#1^2}\f{x}"#, "<msup"),
                  ("renewcommand", #"\newcommand{\f}{x}\renewcommand{\f}{y}\f"#, ">y</mi>"),
                  ("edef", #"\def\a{x}\edef\f{\a}\def\a{y}\f"#, ">x</mi>"),
                  ("fraction", #"\edef\f{\frac{x}{y}}\f"#, "<mfrac"),
                  ("noexpand", #"\def\a{x}\edef\f{\noexpand\a}\def\a{y}\f"#, ">y</mi>"),
                  ("arity-ten", #"\newcommand{\f}[10]{#1}\f1234567890"#, ">1</mn>"),
                  ("choice", #"\TextOrMath{q}{\frac{x}{y}}"#, "<mfrac"),
                  ("first", #"\@firstoftwo{x}{y}"#, ">x</mi>"),
                  ("expandafter", #"\def\a{\b}\def\b{x}\expandafter\def\a{y}\b"#, ">y</mi>")]
    let engine = FormulaRenderer()
    for (name, source, element) in inputs {
        for backend in [MathFont.kaTeXFonts, .stixTwo] {
            let pdf = try engine.render(.init(tex: source, output: .pdf(backend), documentID: "headless-macro-" + name, revision: 1))
            #expect(pdf.sourceDocument.text.utf8.elementsEqual(source.utf8))
            #expect(CGDataProvider(data: pdf.data as CFData).flatMap(CGPDFDocument.init)?.numberOfPages == 1)
            let png = try engine.render(.init(tex: source, output: .png(backend, pixelsPerPoint: 2), documentID: "headless-macro-" + name, revision: 1))
            let image = try #require(CGImageSourceCreateWithData(png.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(image.width == png.viewport?.pixelWidth && image.height == png.viewport?.pixelHeight)
            #expect(pdf.metrics == png.metrics && pdf.fontResources == png.fontResources)
        }
        let mathML = try engine.render(.init(tex: source, output: .presentationMathML(), documentID: "headless-macro-" + name, revision: 1))
        #expect(String(decoding: mathML.data, as: UTF8.self).contains(element), "\(name)")
        #expect(mathML.mathMLTarget == .presentation)
    }
    do {
        _ = try engine.render(.init(tex: #"\sqrt[3]"#, output: .presentationMathML()))
        Issue.record("Incomplete macro root unexpectedly compiled")
    } catch let failure as FormulaFailure { #expect(failure.stage == .source) }
    let recovered = try engine.render(.init(tex: "x+1", output: .presentationMathML()))
    #expect(!recovered.data.isEmpty)
    do {
        let missing = FormulaRenderer(fontResources: .supplied(.init(math: nil)))
        _ = try missing.render(.init(tex: inputs[0].1, output: .pdf(.stixTwo)))
        Issue.record("Missing STIX font unexpectedly succeeded")
    } catch let failure as FormulaFailure { #expect(failure.stage == .resources) }
}

@Test func renderFailureReadsAsItsMessage() throws {
    do {
        _ = try FormulaRenderer().render(RenderRequest(tex: #"\frac{a"#, output: .svg(.stixTwo)))
        Issue.record("an unclosed brace rendered")
    } catch let failure as FormulaFailure {
        #expect(failure.stage == .source)
        #expect(failure.errorDescription == failure.message)
        #expect(failure.localizedDescription == failure.message)
        #expect(String(describing: failure) == failure.message)
    }
}

/// Text longer than one shaped run (1,024 characters) draws in every font,
/// and so does a formula drawn as its long source (1,261 characters) after
/// exceeding the depth budget.
@Test func longTextAndTheErrorFallbackDrawInEveryFont() throws {
    let engine = FormulaRenderer()
    let long = #"\text{"# + String(repeating: "a", count: 1_100) + "}"
    let deep = String(repeating: #"\sqrt{"#, count: 180) + "x" + String(repeating: "}", count: 180)
    for font in [MathFont.kaTeXFonts, .stixTwo, .ibmPlex] {
        #expect(throws: Never.self, "\(font)") { try engine.render(.init(tex: long, output: .svg(font))) }
        let fallback = try engine.render(.init(tex: deep, output: .svg(font), options: .init(throwOnError: false)))
        #expect(fallback.diagnostics.first?.code == .resourceExhausted, "\(font)")
    }
}

/// A render that stops at a limit says so in words, not as an internal value.
@Test func failuresAtALimitHaveReadableMessages() throws {
    let engine = FormulaRenderer()
    for output in [OutputFormat.svg(.stixTwo), .png(.ibmPlex, pixelsPerPoint: 2), .pdf(.kaTeXFonts)] {
        let failure = try #require(throws: FormulaFailure.self) {
            try engine.render(.init(tex: #"\frac{a+b}{c}"#, output: output, budgets: .init(drawOperations: 2)))
        }
        #expect(!failure.message.contains("Failure("), "\(failure.message)")
        #expect(!failure.message.contains("limitExceeded("), "\(failure.message)")
    }
}
