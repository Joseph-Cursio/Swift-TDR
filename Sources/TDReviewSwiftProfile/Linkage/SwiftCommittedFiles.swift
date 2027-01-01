import Foundation
import TDReviewCore

/// The committed files the linkage reads beyond the test sources the classification kept:
/// changed production files (CL-7) and test-support Swift files (SW-10, WL-1's helpers), on
/// each side, from committed objects only (NFR-4). Paths are relative to the package root.
struct SwiftCommittedFiles: Hashable, Sendable {
    /// Package path → text at base.
    var base: [String: String]
    /// Package path → text at head.
    var head: [String: String]
    /// The package paths whose bytes aren't UTF-8 on one side or both.
    var notUTF8: Set<String> = []

    /// The text of `path` at `revision`.
    func text(of path: String, at revision: Revision) -> String? {
        revision == .base ? base[path] : head[path]
    }

    /// The test-support Swift files at `revision` (SW-10, D19), sorted by path.
    func supportFiles(at revision: Revision, layout: SwiftPackageLayout) -> [SourceFile] {
        (revision == .base ? base : head)
            .filter { Self.isSupportSource($0.key, layout: layout) }
            .map { SourceFile(path: $0.key, contents: $0.value) }
            .sorted { $0.path < $1.path }
    }

    /// Reads, with one `git cat-file --batch` call, every changed production path and every
    /// test-support Swift file on both sides. A file that is not UTF-8 is read as ISO Latin-1,
    /// which decodes any bytes (it is still diffed by line; NFR-1).
    static func read(_ input: SwiftLinkageInput) throws -> Self {
        let prefix = ChangedPathDiff.normalisedPrefix(input.packagePrefix)
        let production = input.analysis.result.changedPaths.filter { $0.pathClass == .production }.map(\.path)
        func wanted(_ revision: Revision, commit: String) throws -> [String: String] {
            let blobs = try input.repository.blobs(at: commit, under: prefix)
            let package = input.analysis.side(revision).package
            let support = package.namedPaths.filter { isSupportSource($0, layout: package.layout) }
            var shas: [String: String] = [:]
            for path in production + support {
                shas[path] = blobs[prefix.isEmpty ? path : "\(prefix)/\(path)"]
            }
            return shas
        }
        let baseSHAs = try wanted(.base, commit: input.base)
        let headSHAs = try wanted(.head, commit: input.head)
        let contents = try input.repository.contents(ofBlobs: Array(baseSHAs.values) + Array(headSHAs.values))
        var undecoded: Set<String> = []
        for (path, sha) in Array(baseSHAs) + Array(headSHAs) {
            if let bytes = contents[sha], String(bytes: bytes, encoding: .utf8) == nil {
                undecoded.insert(path)
            }
        }
        func texts(_ shas: [String: String]) -> [String: String] {
            shas.compactMapValues { sha in
                contents[sha].flatMap { String(bytes: $0, encoding: .utf8) ?? String(bytes: $0, encoding: .isoLatin1) }
            }
        }
        return Self(base: texts(baseSHAs), head: texts(headSHAs), notUTF8: undecoded)
    }

    private static func isSupportSource(_ path: String, layout: SwiftPackageLayout) -> Bool {
        path.hasSuffix(".swift") && layout.classify(path).pathClass == .testSupport
    }
}
