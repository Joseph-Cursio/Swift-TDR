import Foundation

/// The corpus directory (`docs/corpus/` by default) and its files: paths, and deterministic JSON
/// and JSON Lines reading and writing (NFR-1).
public struct CorpusStore: Hashable, Sendable {
    /// The corpus directory.
    public let root: URL

    /// `frame.json`.
    public var frameURL: URL { root.appendingPathComponent("frame.json") }
    /// `frame-repos.jsonl`.
    public var frameReposURL: URL { root.appendingPathComponent("frame-repos.jsonl") }
    /// `ledger.json`.
    public var ledgerURL: URL { root.appendingPathComponent("ledger.json") }
    /// `contamination.json`.
    public var contaminationURL: URL { root.appendingPathComponent("contamination.json") }
    /// `revid.yml`, the configuration every corpus build passes to TD-Review.
    public var tdReviewConfigURL: URL { root.appendingPathComponent("revid.yml") }
    /// `prs/`.
    public var pullRequestsDirectory: URL { root.appendingPathComponent("prs", isDirectory: true) }
    /// `draws/`.
    public var drawsDirectory: URL { root.appendingPathComponent("draws", isDirectory: true) }

    /// The files and directories the corpus commands write: `frame.json`, `frame-repos.jsonl`,
    /// `ledger.json`, `prs/` and `draws/`. Not `revid.yml` or `contamination.json`, which are inputs to
    /// a build and a frame, nor the README.
    public var outputPaths: [URL] {
        [frameURL, frameReposURL, ledgerURL, pullRequestsDirectory, drawsDirectory]
    }

    /// A store rooted at `root`.
    public init(root: URL) {
        self.root = root
    }

    /// `prs/<database_id>.json`.
    public func pullRequestsURL(databaseId: Int) -> URL {
        pullRequestsDirectory.appendingPathComponent("\(databaseId).json")
    }

    /// `draws/<name>/`.
    public func drawDirectory(_ name: String) -> URL {
        drawsDirectory.appendingPathComponent(name, isDirectory: true)
    }

    /// `draws/<name>/<file>`.
    public func drawFile(_ name: String, _ file: String) -> URL {
        drawDirectory(name).appendingPathComponent(file)
    }

    /// Whether a file or directory exists at `url`.
    public func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Refuses a corpus directory that does not exist (a mistyped `--corpus`), so a command that reads
    /// an optional file, such as `corpus ledger`, does not read a missing corpus as an empty one.
    public func requireRoot() throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CorpusError.missingInput("no corpus directory at \(root.path)")
        }
    }

    /// The names of the directories under `draws/`, sorted.
    public func drawDirectoryNames() throws -> [String] {
        guard exists(drawsDirectory) else {
            return []
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: drawsDirectory.path)
        return names.filter { name in
            var isDirectory: ObjCBool = false
            let path = drawsDirectory.appendingPathComponent(name).path
            return !name.hasPrefix(".") && FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
        .sorted()
    }

    /// Writes `data` to `url` atomically, creating its directory.
    public func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// Writes `value` as a JSON document (``CorpusCoding/json(_:)``).
    public func writeJSON(_ value: some Encodable, to url: URL) throws {
        try write(try CorpusCoding.json(value), to: url)
    }

    /// Writes `values` as JSON Lines (``CorpusCoding/jsonLines(_:)``), in the given order.
    public func writeJSONLines(_ values: [some Encodable], to url: URL) throws {
        try write(try CorpusCoding.jsonLines(values), to: url)
    }

    /// The bytes at `url`; a missing file throws ``CorpusError/missingInput(_:)``.
    public func read(_ url: URL) throws -> Data {
        guard exists(url) else {
            throw CorpusError.missingInput("\(relativePath(url)) does not exist")
        }
        return try Data(contentsOf: url)
    }

    /// The JSON document at `url`; one that does not decode throws ``CorpusError/invalidInput(_:)``.
    public func readJSON<Value: Decodable>(_ type: Value.Type, from url: URL) throws -> Value {
        let data = try read(url)
        do {
            return try CorpusCoding.decode(type, from: data)
        } catch {
            throw CorpusError.invalidInput("\(relativePath(url)) does not decode: \(error)")
        }
    }

    /// The JSON Lines file at `url`.
    public func readJSONLines<Value: Decodable>(_ type: Value.Type, from url: URL) throws -> [Value] {
        let data = try read(url)
        do {
            return try CorpusCoding.decodeLines(type, from: data)
        } catch {
            throw CorpusError.invalidInput("\(relativePath(url)) does not decode: \(error)")
        }
    }

    /// `url` relative to the corpus directory, for messages.
    public func relativePath(_ url: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath + "/") else {
            return path
        }
        return String(path.dropFirst(rootPath.count + 1))
    }
}
