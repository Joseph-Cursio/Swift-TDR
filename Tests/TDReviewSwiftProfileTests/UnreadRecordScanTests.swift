import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E124: what the reader says of a stream's records of another version, from the version 0 lines of a capture.
@Suite("E124: records of another version give their targets and how their processes ended")
struct UnreadRecordScanTests {
    private static func own() throws -> [String] {
        let stream = OwnTestingCaptures.root.appendingPathComponent("Captures/swift-6.4.4/own-0.99.0.jsonl")
        let lines = try String(contentsOf: stream, encoding: .utf8).split(separator: "\n").map(String.init)
        return lines.filter { OwnTestingCaptures.Line(text: $0[...]).isOwn }
    }

    private static func isKind(_ line: String, _ kinds: String...) -> Bool {
        kinds.contains { line.contains("\"kind\":\"\($0)\"") }
    }

    private static func unread(_ lines: [String], targets: [String] = ["OwnTests"]) throws -> UnreadRecords {
        let reader = try SwiftTestingStreamReader(
            version: "6.4", packageRoot: nil, locator: nil, modules: TestModuleNames(targets: targets)
        )
        do {
            let reading = try reader.read(Data((lines.joined(separator: "\n") + "\n").utf8))
            return try #require(reading.unread)
        } catch let StreamFormatError.versionMismatch(_, found, _) {
            return found
        }
    }

    @Test("Processes that ended well, one or two")
    func complete() throws {
        let own = try Self.own()
        let expected = UnreadRecords(versions: ["0"], modules: ["OwnTests"], endedEarly: false)
        #expect(try Self.unread(own) == expected)
        #expect(try Self.unread(own + own) == expected)
    }

    @Test("A process that died while it ran, last or before another, or while it listed its tests")
    func died() throws {
        let own = try Self.own()
        let cut = own.filter { !Self.isKind($0, "runEnded") }
        #expect(try Self.unread(cut).endedEarly)
        #expect(try Self.unread(cut + own).endedEarly)
        #expect(try Self.unread(own.filter { Self.isKind($0, "function", "suite") }).endedEarly)
    }

    @Test("A process that listed no test names no target")
    func emptyRun() throws {
        let empty = try Self.own().filter { Self.isKind($0, "runStarted", "runEnded") }
        try #require(empty.count == 2)
        #expect(try Self.unread(empty) == UnreadRecords(versions: ["0"], modules: [], endedEarly: false))
    }

    @Test("A target whose module has another name is given its own (E119)")
    func moduleNames() throws {
        let renamed = try Self.own().map { $0.replacingOccurrences(of: "OwnTests.", with: "Own_Tests.") }
        #expect(try Self.unread(renamed, targets: ["Own-Tests"]).modules == ["Own-Tests"])
    }
}
