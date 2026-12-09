import Foundation
import SwiftMathDigest

/// Test/review infrastructure only. No production engine target depends on this
/// target, and retrieving old evidence never supplies a parser implementation.
package enum PinnedEvidenceStore {
    package struct Record: Decodable, Sendable {
        package let path: String
        package let ref: String
        package let blob: String
        package let bytes: Int
        package let sha256: String
        package let mode: String
    }

    private struct Index: Decodable { let files: [Record] }

    private static func descriptor(_ relativePath: String, root: URL) throws -> Record {
        let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.hasPrefix("/"), !relativePath.contains("\\"),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw EvidenceError.invalid("Unsafe semantic evidence path")
        }
        let index = try JSONDecoder().decode(Index.self, from: Data(contentsOf:
            root.appendingPathComponent("Evidence/Archive/INDEX.json")))
        let matches = index.files.filter { $0.path == relativePath }
        guard matches.count == 1 else { throw EvidenceError.invalid("Missing/ambiguous pinned evidence descriptor: \(relativePath)") }
        return matches[0]
    }

    package static func read(_ relativePath: String, root: URL) throws -> Data {
        try read(descriptor(relativePath, root: root), root: root)
    }

    /// Two bounded passes: verify the immutable input before caller work, then
    /// stream and independently rehash all consumed bytes. No bulk restore/Data.
    package static func forEachVerifiedChunk(_ relativePath: String, root: URL,
                                            consume: (Data) throws -> Void) throws {
        try forEachVerifiedChunk(descriptor(relativePath, root: root), root: root, consume: consume)
    }

    package static func forEachVerifiedChunk(_ record: Record, root: URL,
                                            consume: (Data) throws -> Void) throws {
        try chunks(record, root: root) { _ in }
        try chunks(record, root: root, consume: consume)
    }

    private static func chunks(_ record: Record, root: URL, consume: (Data) throws -> Void) throws {
        let parts = record.path.split(separator: "/", omittingEmptySubsequences: false)
        guard (0...512 * 1024 * 1024).contains(record.bytes), record.blob.count == 40, record.ref.count == 40,
              record.sha256.count == 64, !record.path.hasPrefix("/"), !record.path.contains("\\"),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              record.mode == "100644" || record.mode == "100755",
              (record.blob + record.ref + record.sha256).allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw EvidenceError.invalid("Invalid bounded evidence stream descriptor")
        }
        var count = 0
        var hasher = Digest.Accumulator()
        func block(_ data: Data, hasher: inout Digest.Accumulator) throws {
            guard data.count <= record.bytes - count else { throw EvidenceError.invalid("Oversized evidence stream") }
            count += data.count; hasher.update(data); try consume(data)
        }
        let local = root.appendingPathComponent(record.path)
        if FileManager.default.fileExists(atPath: local.path) {
            let values = try local.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
            guard values.isSymbolicLink == false, values.isRegularFile == true, values.fileSize == record.bytes else {
                throw EvidenceError.invalid("Wrong present evidence stream size/kind")
            }
            let handle = try FileHandle(forReadingFrom: local); defer { try? handle.close() }
            while let data = try handle.read(upToCount: 64 * 1024), !data.isEmpty { try block(data, hasher: &hasher) }
        } else {
            #if os(macOS)
            let process = Process(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["cat-file", "blob", record.blob]; process.currentDirectoryURL = root
            process.standardInput = FileHandle.nullDevice; process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            defer { if process.isRunning { process.terminate() }; process.waitUntilExit() }
            while let data = try output.fileHandleForReading.read(upToCount: 64 * 1024), !data.isEmpty { try block(data, hasher: &hasher) }
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw EvidenceError.invalid("Immutable evidence stream unavailable") }
            #else
            throw EvidenceError.invalid("Retired evidence Git stream unqualified on this platform")
            #endif
        }
        let digest = Digest.hex(hasher.finalize())
        guard count == record.bytes, digest == record.sha256 else { throw EvidenceError.invalid("Evidence stream hash/length mismatch") }
    }

    package static func read(_ record: Record, root: URL) throws -> Data {
        guard (0...512 * 1024 * 1024).contains(record.bytes),
              record.sha256.count == 64, record.blob.count == 40, record.ref.count == 40,
              (record.sha256 + record.blob + record.ref).allSatisfy({ "0123456789abcdef".contains($0) }),
              record.mode == "100644" || record.mode == "100755" else {
            throw EvidenceError.invalid("Invalid pinned evidence identity")
        }
        let components = record.path.split(separator: "/", omittingEmptySubsequences: false)
        guard !record.path.hasPrefix("/"), !record.path.contains("\\"),
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw EvidenceError.invalid("Unsafe pinned evidence path")
        }
        let local = root.appendingPathComponent(record.path)
        if FileManager.default.fileExists(atPath: local.path) {
            let values = try local.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
            guard values.isSymbolicLink == false, values.isRegularFile == true,
                  values.fileSize == record.bytes else { throw EvidenceError.invalid("Wrong present evidence size/kind") }
            // Wrong present bytes never silently fall through to an older copy.
            return try checked(Data(contentsOf: local, options: .mappedIfSafe), record)
        }
        #if os(macOS)
        let process = Process(), output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["cat-file", "blob", record.blob]
        process.currentDirectoryURL = root
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output; process.standardError = errors
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        var data = Data()
        while let block = try output.fileHandleForReading.read(upToCount: 64 * 1024), !block.isEmpty {
            guard block.count <= record.bytes - data.count else {
                throw EvidenceError.invalid("Oversized immutable evidence blob")
            }
            data.append(block)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw EvidenceError.invalid("Immutable evidence blob unavailable") }
        return try checked(data, record)
        #else
        throw EvidenceError.invalid("Retired evidence Git reader is not qualified on this platform")
        #endif
    }

    private static func checked(_ data: Data, _ record: Record) throws -> Data {
        let digest = Digest.hex(Digest.sha256(data))
        guard data.count == record.bytes, digest == record.sha256 else {
            throw EvidenceError.invalid("Pinned evidence hash/length mismatch: \(record.path)")
        }
        return data
    }

    private enum EvidenceError: Error { case invalid(String) }
}
