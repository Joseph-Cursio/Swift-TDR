import RevidCore

/// D20: the one path each Swift file of a test or test-support target goes by, for a target that reaches a
/// directory by several paths.
///
/// SwiftPM takes each real directory of a target once, under the path the file system happens to list last, so the
/// tree can't say which path the compiler and the runner will report. Files are the same when their directory and
/// name are: a link to a file is compiled as a file of its own, and two targets that reach one directory each compile
/// it. Files that are not Swift keep every path, since a test can read them by any.
struct LinkedFileNames: Hashable, Sendable {
    /// No file is reached by several paths.
    static let empty = Self(names: [:])

    /// The header line of a revision with such a file.
    static let disclosure = "a Swift file that a target reaches by several directory paths is listed once, "
        + "under one of them (D20)"

    /// Every other path of such a file → its name, relative to the package root.
    let names: [String: String]

    var isEmpty: Bool { names.isEmpty }

    /// Each side's names (none, at no cost, without a directory link). A file goes by its real path when the target
    /// compiles it there, else by the smallest path at which it does; but a path both revisions compile comes first,
    /// so that adding, removing or turning round a link moves no file.
    static func names(base: LinkedFileSide, head: LinkedFileSide) -> (base: Self, head: Self) {
        let headNames = Self(names: head.names { base.compiles($0) })
        let baseNames = Self(names: base.names { head.compiles($0) && headNames.isName($0) })
        return (baseNames, headNames)
    }

    /// The name of the file at `path`.
    func name(of path: String) -> String {
        names[path] ?? path
    }

    /// Whether `path` is not merely another path of a file that goes by another name.
    func isName(_ path: String) -> Bool {
        names[path] == nil
    }

    /// `blobs`, keyed by repository-relative path, without the other paths of the files named here.
    func named(_ blobs: [String: String], packagePrefix: String) -> [String: String] {
        guard !isEmpty else {
            return blobs
        }
        return blobs.filter { path, _ in
            ChangedPathDiff.packageRelativePath(path, prefix: packagePrefix).map(isName) ?? true
        }
    }
}
