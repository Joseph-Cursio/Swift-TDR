import Foundation
import Testing

/// The draft contract with the metrics tool (`docs/metrics-provider-contract.md`; OQ-15, SW-30): its committed example
/// meets its schemas and gives the deltas the document's table states.
@Suite("Metrics-provider contract: the example meets the schemas and the stated deltas (OQ-15, SW-30)")
struct MetricsProviderContractTests {
    private struct Output: Decodable {
        var side: String
        var functions: [MetricsProviderFunction]
    }

    private static let docs = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("docs", isDirectory: true)

    private static func example(_ path: String) throws -> Data {
        try Data(contentsOf: docs.appendingPathComponent("conformance/metrics-provider/" + path))
    }

    private static func output(_ side: String) throws -> Output {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Output.self, from: example(side + ".json"))
    }

    /// The declaration's body: its lines after the signature's, each trimmed.
    private static func body(_ function: MetricsProviderFunction, side: String) throws -> [String] {
        let text = try #require(String(data: example(side + "/" + function.file), encoding: .utf8))
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        try #require(function.range.endLine <= lines.count)
        return lines[function.range.startLine..<function.range.endLine]
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    @Test("Requests and outputs validate against their schemas", arguments: ["base", "head"])
    func validates(side: String) throws {
        for (schema, file) in [("request", side + "-request.json"), ("output", side + ".json")] {
            let path = "schema/metrics-provider-\(schema).schema.json"
            let validator = try SchemaValidator(schema: Data(contentsOf: Self.docs.appendingPathComponent(path)))
            #expect(try validator.errors(in: Self.example(file)).isEmpty, "\(file)")
        }
    }

    @Test("Functions are in the stated order, keys are unique, and each range spans its declaration",
          arguments: ["base", "head"])
    func shape(side: String) throws {
        let output = try Self.output(side)
        #expect(output.side == side)
        #expect(Set(output.functions.map(\.key)).count == output.functions.count)
        let order = output.functions.map { ($0.file, $0.range.startLine, $0.range.startColumn, $0.key) }
        #expect(zip(order, order.dropFirst()).allSatisfy { $0 < $1 })
        let starts = [
            "accessor": ["get {", "set {"], "computed_getter": ["{"], "initializer": ["init("],
            "function": ["func ", "private func ", "static func "],
        ]
        for function in output.functions {
            let text = try #require(String(data: Self.example(side + "/" + function.file), encoding: .utf8))
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { Array($0.utf8) }
            let range = function.range
            try #require(range.endLine <= lines.count, "\(function.key)")
            let start = String(bytes: lines[range.startLine - 1].dropFirst(range.startColumn - 1), encoding: .utf8)
            #expect(starts[function.kind]?.contains { start?.hasPrefix($0) == true } == true, "\(function.key)")
            let last = lines[range.endLine - 1].dropFirst(range.endColumn - 1).first
            #expect(last == UInt8(ascii: "}"), "\(function.key)")
        }
    }

    @Test("The matching steps give the deltas the document's table states")
    func deltas() throws {
        let matching = try MetricsProviderMatching(
            base: Self.output("base").functions, head: Self.output("head").functions
        ) { try Self.body($0, side: $1) }
        #expect(matching.deltas == [
            "key: Basket.init(prices:) → Basket.init(prices:) 1→1 0→0",
            "key: Basket.total.get → Basket.total.get 1→2 0→1",
            "key: Basket.first.get → Basket.first.get 2→2 0→0",
            "key: Basket.first.set → Basket.first.set 1→1 0→0",
            "key: Basket.steps(_:) → Basket.steps(_:) 2→2 2→2",
            "key: Formatter.formatAmount(_:) → Formatter.formatAmount(_:) 4→11 3→14",
            "key: Formatter.render(_:) → Formatter.render(_:) 1→1 0→0",
            "key: Formatter.render(_:) → Formatter.render(_:) 2→3 1→2",
            "key: Money.formatted(locale:) → Money.formatted(locale:) 6→4 5→3",
            "key: Money.isZero() → Money.isZero() 1→1 0→0",
            "body: Basket.label(_:) → Basket.labelled(_:) 3→3 2→2",
            "body: Basket.steps(_:).step(_:) → Basket.steps(_:).step(_:) 3→3 2→2",
            "body: Basket.adds(_:) → Basket.adds(_:) 1→1 0→0",
            "body: Basket.adds(_:) → Basket.adds(_:) 1→1 0→0",
            "body: Formatter.pad(_:) → Formatter.padded(_:) 2→2 1→1",
            "symbol: Money.scaled(by:) → Money.scaled(by:) 1→1 0→0",
        ])
        #expect(matching.removed.isEmpty)
        #expect(matching.linked.isEmpty)
        #expect(matching.new.map(\.symbol) == [
            "Basket.label(_:)", "Basket.steps(_:).step(_:)", "Money.zero()", "rate(of:)",
        ])
    }

    @Test("ID-5: overloads whose signatures and bodies all change are removed and new with a link, never merged")
    func possibleSplit() throws {
        let adds = try Self.output("base").functions.filter { $0.symbol == "Basket.adds(_:)" }
        let edited = adds.map { function in
            var copy = function
            copy.key += " edited"
            return copy
        }
        let matching = MetricsProviderMatching(base: adds, head: edited) { [$1, $0.key] }
        #expect(adds.count == 2)
        #expect(matching.linked == Set(adds + edited))
        #expect(matching.new == edited && matching.removed == adds && matching.deltas.isEmpty)
    }

    @Test("SW-5: a function that changed signature, body, kind of accessor and file is matched by its symbol")
    func moved() throws {
        let total = try #require(try Self.output("base").functions.first { $0.symbol == "Basket.total.get" })
        var edited = total
        (edited.key, edited.kind, edited.file) = ("other", "accessor", "Sources/Ledger/Total.swift")
        let matching = MetricsProviderMatching(base: [total], head: [edited]) { [$1, $0.key] }
        #expect(matching.deltas == ["symbol: Basket.total.get → Basket.total.get 1→1 0→0"])
    }
}
