// The draft metrics-provider contract (OQ-15, SW-30) over SwiftCodeMetrics, to check that the library can fill it.
// Not the provider: docs/metrics-provider-contract.md says what is still to decide.
import Foundation
import SwiftCodeMetrics
import SwiftParser

struct Request: Decodable {
    struct File: Decodable { var module: String, path: String }
    var format: Int, side: String, files: [File]
}

struct Answer: Encodable {
    struct File: Encodable { var path: String, status: String, message: String? }
    struct Range: Encodable { var startLine: Int, startColumn: Int, endLine: Int, endColumn: Int }
    struct Function: Encodable {
        var module: String, symbol: String, key: String, kind: String, file: String, range: Range
        var cyclomatic: Int, cognitive: Int, hasSyntaxErrors: Bool, positionalKey: Bool
    }
    var format = 1, provider = "swift-code-metrics"
    var providerVersion: String, definitionVersion: String, side: String, files: [File], functions: [Function]
}

func option(_ name: String) -> URL {
    let arguments = CommandLine.arguments
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else {
        FileHandle.standardError.write(Data("usage: MetricsProvider --tree <dir> --request <file> --output <file>\n".utf8))
        exit(2)
    }
    return URL(fileURLWithPath: arguments[index + 1])
}

let tree = option("--tree"), output = option("--output")
let decoder = JSONDecoder()
let request = try decoder.decode(Request.self, from: Data(contentsOf: option("--request")))
guard request.format == 1 else {
    FileHandle.standardError.write(Data("unsupported request format \(request.format)\n".utf8))
    exit(2)
}
var files: [Answer.File] = []
var functions: [Answer.Function] = []
for file in request.files {
    guard let source = try? String(contentsOf: tree.appendingPathComponent(file.path), encoding: .utf8) else {
        files.append(.init(path: file.path, status: "failed", message: "not readable as UTF-8"))
        continue
    }
    files.append(.init(path: file.path, status: "read", message: nil))
    // The path relative to the tree goes into private functions' keys: an absolute one would differ between the sides.
    let input = SourceFileInput(path: file.path, tree: Parser.parse(source: source))
    var symbols: [Int: String] = [:]
    for record in SwiftCodeMetrics.functionMetrics(of: input, module: file.module).functions {
        // The library has no field for the enclosing type; it is the key's text before the first "::".
        let parts = record.key.text.components(separatedBy: "::")
        let type = parts.count > 1 ? parts[0].components(separatedBy: " where ")[0] : ""
        let prefix = record.parentID.map { symbols[$0] ?? "" } ?? type
        let symbol = prefix.isEmpty ? record.name : prefix + "." + record.name
        symbols[record.id] = record.kind == .topLevelCode ? "" : symbol
        // A property initialiser has a record only when it scores above zero, so it would read as new or removed.
        // Top-level code is not a function.
        guard record.kind != .propertyInitializer, record.kind != .topLevelCode, let lines = record.lines else { continue }
        functions.append(.init(
            module: file.module, symbol: symbol, key: record.key.description, kind: record.kind.rawValue, file: file.path,
            range: .init(startLine: lines.startLine, startColumn: lines.startColumn,
                         endLine: lines.endLine, endColumn: lines.endColumn),
            cyclomatic: record.complexity.mccabe, cognitive: record.complexity.cognitive,
            hasSyntaxErrors: record.complexity.hasSyntaxErrors, positionalKey: false
        ))
    }
}
// The library numbers repeated keys in order of appearance (" #2"): every key of such a group depends on position.
func unnumbered(_ key: String) -> String {
    key.replacingOccurrences(of: #" #\d+(?= |$)"#, with: "", options: .regularExpression)
}
let groups = Dictionary(grouping: functions) { unnumbered($0.key) }
for index in functions.indices {
    functions[index].positionalKey = (groups[unnumbered(functions[index].key)]?.count ?? 0) > 1
}
files.sort { $0.path < $1.path }
functions.sort {
    ($0.file, $0.range.startLine, $0.range.startColumn, $0.key) < ($1.file, $1.range.startLine, $1.range.startColumn, $1.key)
}
let version = SwiftCodeMetrics.version
let encoder = JSONEncoder()
encoder.keyEncodingStrategy = .convertToSnakeCase
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
let answer = Answer(providerVersion: version.library, definitionVersion: version.complexityDefinition,
                    side: request.side, files: files, functions: functions)
try (encoder.encode(answer) + Data("\n".utf8)).write(to: output)
