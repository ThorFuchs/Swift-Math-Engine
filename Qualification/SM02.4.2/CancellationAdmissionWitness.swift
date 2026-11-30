import Foundation
import Testing
@testable import RhoeMathHeadless

private enum AdmissionWitnessError: Error {
    case unexpectedEvent, unexpectedSuccess, wrongFailureStage, deadline,
         destinationChanged, ownerCleanup, recoveryFailed
}

private final class AdmissionCancellationGate: @unchecked Sendable {
    let release = DispatchSemaphore(value: 0)
    let stream: AsyncStream<String>
    private let signal: AsyncStream<String>.Continuation
    private let lock = NSLock()
    private let limit: TimeInterval
    private var first = true
    private var timedOut = false
    private var events: [String] = []
    private var closes: [Bool] = []

    init(limit: TimeInterval = 30) {
        let pair = AsyncStream<String>.makeStream()
        stream = pair.stream
        signal = pair.continuation
        self.limit = limit
    }

    func record(_ value: String) { lock.withLock { events.append(value) } }
    func close(_ value: Bool) { lock.withLock { closes.append(value) } }
    func snapshot() -> ([String], Bool, [Bool]) {
        lock.withLock { (events, timedOut, closes) }
    }

    func beforePublication() {
        let active = lock.withLock {
            if !first { return false }
            first = false
            return true
        }
        guard active else { return }
        record("barrier-arrived")
        signal.yield("arrived")
        let deadline = Date().addingTimeInterval(limit)
        while !withUnsafeCurrentTask(body: { $0?.isCancelled ?? false }) {
            if Date() >= deadline {
                lock.withLock { timedOut = true }
                record("barrier-timeout")
                signal.yield("timeout")
                return
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
        record("cancellation-observed-in-task")
        signal.yield("observed")
        guard release.wait(timeout: .now() + limit) == .success else {
            lock.withLock { timedOut = true }
            record("release-timeout")
            signal.yield("timeout")
            return
        }
        record("barrier-released")
    }
}

private func printAdmission(_ marker: String, _ payload: [String: Any]) throws {
    let bytes = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    print(marker + " " + String(decoding: bytes, as: UTF8.self))
}

@Test func admissionCancellationDeliveryAndSameEngineRecovery() async throws {
    for format in ["pdf", "mathml"] {
        let gate = AdmissionCancellationGate()
        let hooks = HeadlessTestHooks(beforePublication: { gate.beforePublication() },
                                      ownerClosed: { gate.close($0) })
        let engine = HeadlessEngine(testHooks: hooks)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("result")
        let original = Data("original".utf8)
        try original.write(to: destination)
        let output: HeadlessOutput = format == "pdf" ? .pdf(.kaTeXFonts) : .presentationMathML
        let task = Task.detached { try engine.write(.init(source: "x", output: output), to: destination) }
        defer { gate.release.signal(); task.cancel() }
        var iterator = gate.stream.makeAsyncIterator()
        guard await iterator.next() == "arrived" else { throw AdmissionWitnessError.unexpectedEvent }
        gate.record("cancellation-requested")
        task.cancel()
        guard await iterator.next() == "observed" else { throw AdmissionWitnessError.deadline }
        gate.record("release-requested")
        gate.release.signal()
        do {
            _ = try await task.value
            throw AdmissionWitnessError.unexpectedSuccess
        } catch let failure as HeadlessFailure {
            guard failure.stage == .cancelled else { throw AdmissionWitnessError.wrongFailureStage }
        }
        gate.record("engine-refused-cancelled")
        guard try Data(contentsOf: destination) == original else { throw AdmissionWitnessError.destinationChanged }
        gate.record("destination-preserved")
        let before = gate.snapshot()
        guard !before.1, before.2 == (format == "pdf" ? [true] : []) else { throw AdmissionWitnessError.ownerCleanup }
        gate.record("owner-cleanup-verified")
        let recovered = try engine.write(.init(source: "x", output: output), to: destination)
        guard !recovered.data.isEmpty, try Data(contentsOf: destination) == recovered.data else {
            throw AdmissionWitnessError.recoveryFailed
        }
        if format == "pdf" {
            guard recovered.data.starts(with: Data("%PDF-".utf8)) else { throw AdmissionWitnessError.recoveryFailed }
        } else {
            guard String(decoding: recovered.data, as: UTF8.self).contains("<math") else { throw AdmissionWitnessError.recoveryFailed }
        }
        gate.record("same-engine-recovered")
        let after = gate.snapshot()
        guard !after.1, after.2 == (format == "pdf" ? [true, true] : []) else { throw AdmissionWitnessError.ownerCleanup }
        try printAdmission("SM0242_CANCEL_ADMISSION", [
            "format": format, "events": after.0, "barrierTimedOut": after.1,
            "ownerClosesBeforeRecovery": before.2, "ownerClosesAfterRecovery": after.2,
            "destinationPreserved": true, "sameEngineRecovery": true,
            "recoveryBytes": recovered.data.count
        ])
    }
}

@Test func admissionCancellationTimeoutInvalidatesWitness() async throws {
    let gate = AdmissionCancellationGate(limit: 0.2)
    let task = Task.detached { gate.beforePublication() }
    var iterator = gate.stream.makeAsyncIterator()
    guard await iterator.next() == "arrived", await iterator.next() == "timeout" else {
        gate.release.signal()
        task.cancel()
        throw AdmissionWitnessError.unexpectedEvent
    }
    await task.value
    let state = gate.snapshot()
    guard state.1, state.0 == ["barrier-arrived", "barrier-timeout"] else { throw AdmissionWitnessError.deadline }
    try printAdmission("SM0242_CANCEL_TIMEOUT_CONTROL", ["result": "invalidated", "events": state.0])
}
