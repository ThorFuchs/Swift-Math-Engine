#if os(macOS)
import Foundation
import Dispatch
import Synchronization
import Testing
@testable import RhoeMathHeadless

private final class SM0242CancellationTrace: Sendable {
    let events = Mutex<[String: UInt64]>([:])
    let timedOut = Mutex<Bool?>(nil)
    let closed = Mutex<[Bool]>([])
    func mark(_ event: String) {
        let now = DispatchTime.now().uptimeNanoseconds
        events.withLock { $0[event] = now }
    }
}

/// Diagnostic only. Runs beside the unchanged original Headless tests; it
/// records whether this independent copy of their bounded barrier timed out.
@Test func sm0242CancellationTimingDiagnostic() async throws {
    for mathML in [false, true] {
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let trace = SM0242CancellationTrace()
        let hooks = HeadlessTestHooks(beforePublication: {
            trace.mark("hook-enter")
            signal.yield(())
            trace.mark("after-yield")
            let result = release.wait(timeout: .now() + 15)
            trace.mark(result == .timedOut ? "wait-timeout" : "wait-released")
            trace.timedOut.withLock { $0 = (result == .timedOut) }
        }, ownerClosed: { value in trace.closed.withLock { $0.append(value) } })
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
        task.cancel()
        trace.mark("cancel-returned")
        release.signal()
        signal.finish()
        let outcome: String
        do { _ = try await task.value; outcome = "returned" }
        catch let failure as HeadlessFailure { outcome = failure.stage.rawValue }
        trace.mark("task-finished")
        let preserved = try Data(contentsOf: destination) == original
        guard let timedOut = trace.timedOut.withLock({ $0 }) else { throw CancellationError() }
        let closed = trace.closed.withLock { $0 }
        let record: [String: Any] = ["format": mathML ? "mathml" : "pdf", "outcome": outcome,
                                     "timedOut": timedOut, "destinationPreserved": preserved,
                                     "ownerClosed": closed, "eventsNanoseconds": trace.events.withLock { $0 }]
        let bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        print("SM0242_CANCELLATION_DIAGNOSTIC " + String(decoding: bytes, as: UTF8.self))
        #expect(timedOut == false)
        #expect(outcome == "cancelled")
        #expect(preserved)
        #expect(closed == (mathML ? [] : [true]))
    }
}
#endif
