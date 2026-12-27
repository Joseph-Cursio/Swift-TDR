/// One function of a metrics provider's output, as far as the tests read it (`docs/metrics-provider-contract.md`,
/// SW-30).
struct MetricsProviderFunction: Decodable, Hashable {
    struct Range: Decodable, Hashable {
        var startLine: Int
        var startColumn: Int
        var endLine: Int
        var endColumn: Int
    }

    var module: String
    var symbol: String
    var key: String
    var kind: String
    var file: String
    var range: Range
    var cyclomatic: Int
    var cognitive: Int
    var positionalKey: Bool
}
