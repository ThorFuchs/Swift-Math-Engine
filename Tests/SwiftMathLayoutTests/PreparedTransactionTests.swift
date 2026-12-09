import XCTest
import Darwin
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout

final class PreparedTransactionTests: XCTestCase {
    private func notation(_ source: String) throws -> ValidatedNotationDocument {
        try C04Support.compile(source, id: "C08.transaction", registry: RegistrySnapshot.selected()).2
    }
    func testFreshAndReusedGeometryAndExactRequestIdentity() throws {
        let documents = try [notation("x^2"), notation("\\frac{a}{b}"), notation("x^2")]
        let fresh = try documents.map { document in
            let owner = try KaTeXFontProvider(); defer { try? owner.close() }
            let request = try LayoutRequest(notation: document, profile: .katex019,
                nominalSize: DrawingPoints(20), resources: owner.closure)
            return try KaTeXLayout(metrics: owner.metrics).layout(request)
        }
        let first = try XCTUnwrap(documents.first)
        var retained: KaTeXPreparedTransaction?
        let reused = try KaTeXPreparedTransaction.withOwner(context: .legacy, registry: first.draft.registry,
            schemaVersion: first.schemaVersion, notationProducer: first.draft.producer) { owner in
            retained = owner
            return try documents.enumerated().map { index, document in
                let request = try LayoutRequest(notation: document, profile: .katex019,
                    nominalSize: DrawingPoints(20), resources: owner.closure)
                return try owner.perform(token: .init(id: "request", generation: UInt64(index)), request: request) { resource in
                    guard case .prepared = try resource.prepare(.init(profile: request.profile, resources: request.resources)) else {
                        throw ContractError.invalid("Preparation missing")
                    }
                    _ = try resource.withVerifiedFont(KaTeXFace.main.fontID, pointSize: DrawingPoints(20)) { _ in }
                    return try KaTeXLayout(metrics: resource.metrics).layout(request)
                }
            }
        }
        XCTAssertEqual(fresh, reused)
        XCTAssertThrowsError(try retained?.prepare(.init(profile: .katex019, resources: firstClosure(fresh))))
    }
    func testBoundedCountProfileMutationAndPhysicalThreadAreEnforced() throws {
        let document = try notation("x")
        for mutate in [false, true] {
            try KaTeXPreparedTransaction.withOwner(context: .legacy, registry: document.draft.registry,
                schemaVersion: document.schemaVersion, notationProducer: document.draft.producer, maximumRequests: 1) { owner in
                var thread: pthread_t?
                XCTAssertEqual(pthread_create(&thread, nil, { pointer in
                    let borrowed = Unmanaged<KaTeXPreparedTransaction>.fromOpaque(pointer).takeUnretainedValue()
                    do { try borrowed.close(); return UnsafeMutableRawPointer(bitPattern: 2) }
                    catch ContractError.invalid(let message) where message.contains("creating thread") { return nil }
                    catch { return UnsafeMutableRawPointer(bitPattern: 3) }
                }, Unmanaged.passUnretained(owner).toOpaque()), 0)
                var result: UnsafeMutableRawPointer?
                XCTAssertEqual(pthread_join(try XCTUnwrap(thread), &result), 0)
                XCTAssertNil(result)
                let request = try LayoutRequest(notation: document, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
                let _: Int = try owner.perform(token: .init(id: "ok", generation: 1), request: request) { _ in 1 }
                let changed = try LayoutRequest(notation: document, profile: mutate ? .openTypeV1 : .katex019,
                    nominalSize: DrawingPoints(40), resources: owner.closure)
                XCTAssertThrowsError(try owner.perform(token: .init(id: "over-budget", generation: 2), request: changed) { _ in 2 })
                XCTAssertThrowsError(try owner.perform(token: .init(id: "later", generation: 3), request: request) { _ in 3 })
            }
        }
        try KaTeXPreparedTransaction.withOwner(context: .legacy, registry: document.draft.registry,
            schemaVersion: document.schemaVersion, notationProducer: document.draft.producer) { owner in
            let changed = try LayoutRequest(notation: document, profile: .openTypeV1, nominalSize: DrawingPoints(20), resources: owner.closure)
            XCTAssertThrowsError(try owner.perform(token: .init(id: "mutated-profile", generation: 1), request: changed) { _ in 0 })
        }
    }
    private final class BorrowedAttempt {
        let owner:KaTeXPreparedTransaction
        let request:LayoutRequest
        init(_ owner:KaTeXPreparedTransaction,_ request:LayoutRequest) {self.owner=owner;self.request=request}
    }
    func testSelectedTransactionRejectsForeignThreadPerformAndFontAccessBeforeCallback() throws {
        let registry=try RegistrySnapshot.fontsF2(),compiler=TeXCompiler(registry:registry)
        let compileRequest=try CompileRequest(sources:.init(primary:.init(key:.init(documentID:"C08.thread",revision:1),text:"x",profile:.katex019)),registry:registry.identity,mode:.inline)
        guard case .compiled(let document)=try compiler.compile(compileRequest) else { return XCTFail("Real selected source unavailable") }
        try KaTeXPreparedTransaction.withOwner(context:.fontStyles,registry:registry.identity,schemaVersion:document.schemaVersion,
            notationProducer:document.draft.producer,selection:registry.fontStyleSelection()) { owner in
            let request=try LayoutRequest(notation:document,profile:.rhoeTeXFontStyleV1,nominalSize:DrawingPoints(20),resources:owner.closure)
            // Test-only borrowed C context, synchronously joined before release. No CTFont,
            // CGFont, Task or unchecked Sendable transport; guards must run before callbacks.
            let borrowed=BorrowedAttempt(owner,request)
            var thread:pthread_t?
            XCTAssertEqual(pthread_create(&thread,nil,{ pointer in
                let value=Unmanaged<BorrowedAttempt>.fromOpaque(pointer).takeUnretainedValue()
                do {
                    let _:Int=try value.owner.perform(token:.init(id:"foreign",generation:1),request:value.request) { _ in 7 }
                    return UnsafeMutableRawPointer(bitPattern:2)
                } catch ContractError.invalid(let message) where message.contains("creating thread") {} catch {return UnsafeMutableRawPointer(bitPattern:3)}
                do {
                    _=try value.owner.withVerifiedFont(KaTeXFace.main.fontID,pointSize:DrawingPoints(20)) { _ in
                        throw ContractError.invalid("Foreign callback must never execute")
                    }
                    return UnsafeMutableRawPointer(bitPattern:4)
                } catch ContractError.invalid(let message) where message.contains("creating thread") {} catch {return UnsafeMutableRawPointer(bitPattern:5)}
                do {try value.owner.close();return UnsafeMutableRawPointer(bitPattern:6)}
                catch ContractError.invalid(let message) where message.contains("creating thread") {return nil}
                catch {return UnsafeMutableRawPointer(bitPattern:7)}
            },Unmanaged.passUnretained(borrowed).toOpaque()),0)
            var result:UnsafeMutableRawPointer?
            XCTAssertEqual(pthread_join(try XCTUnwrap(thread),&result),0);XCTAssertNil(result)
            // A rejected foreign attempt has not consumed its token or invalidated the rightful owner.
            let answer:Int=try owner.perform(token:.init(id:"foreign",generation:1),request:request) { _ in 11 }
            XCTAssertEqual(answer,11)
        }
    }
    private func firstClosure(_ results: [NativeOutcome]) throws -> FontClosure {
        guard case .laidOut(let result) = results[0] else { throw ContractError.invalid("Missing layout") }
        return result.request.resources
    }
    func testFailureInvalidatesAndRejectsDuplicateAndAfterClose() throws {
        let document = try notation("x")
        try KaTeXPreparedTransaction.withOwner(context: .legacy, registry: document.draft.registry,
            schemaVersion: document.schemaVersion, notationProducer: document.draft.producer) { owner in
            let request = try LayoutRequest(notation: document, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
            let token = RequestToken(id: "once", generation: 1)
            let _: Int = try owner.perform(token: token, request: request) { _ in 1 }
            XCTAssertThrowsError(try owner.perform(token: token, request: request) { _ in 2 })
            XCTAssertThrowsError(try owner.perform(token: .init(id: "later", generation: 2), request: request) { _ in 3 })
        }
        enum Expected: Error { case failure }
        var retained: KaTeXPreparedTransaction?
        XCTAssertThrowsError(try KaTeXPreparedTransaction.withOwner(context: .legacy, registry: document.draft.registry,
            schemaVersion: document.schemaVersion, notationProducer: document.draft.producer) { owner -> Int in
            retained = owner
            let request = try LayoutRequest(notation: document, profile: .katex019, nominalSize: DrawingPoints(20), resources: owner.closure)
            return try owner.perform(token: .init(id: "throws", generation: 1), request: request) { _ in throw Expected.failure }
        })
        XCTAssertThrowsError(try retained?.withVerifiedFont(KaTeXFace.main.fontID, pointSize: DrawingPoints(20)) { _ in })
    }
}
