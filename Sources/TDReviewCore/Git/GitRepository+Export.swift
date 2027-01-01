import Foundation

/// NFR-4, SW-8: writing a commit's tree, or part of it, into a scratch workspace.
extension GitRepository {
    /// NFR-4: writes the tree of `commit` into `directory` (created if missing) without touching
    /// the checkout or its index: `git read-tree` into a private index file beside `directory`,
    /// then `git checkout-index` with `directory` as the prefix. Unlike `git archive`, this keeps
    /// paths marked `export-ignore`, which a build may need.
    ///
    /// Paths that differ only in case are all written, the last one winning on a
    /// case-insensitive file system, and reported. A submodule is written from its own
    /// repository in the checkout (`<root>/<path>`) when that repository has the recorded
    /// commit; otherwise it is left empty and reported (E13).
    @discardableResult
    public func export(_ commit: String, to directory: String) throws -> ExportReport {
        try rejectOptionLike(commit, in: ["read-tree", commit])
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let trimmed = directory.hasSuffix("/") ? String(directory.dropLast()) : directory
        let index = trimmed + ".td-review-index"
        defer { try? FileManager.default.removeItem(atPath: index) }
        _ = try GitProcess.checked(["-C", root, "read-tree", "--end-of-options", commit], indexFile: index)
        _ = try GitProcess.checked(
            ["-C", root, "checkout-index", "--all", "--force", "--prefix=\(trimmed)/"], indexFile: index
        )
        let staged = try GitProcess.checked(["-C", root, "ls-files", "--stage", "-z"], indexFile: index)
        var report = ExportReport()
        var paths: [String] = []
        for record in staged.split(separator: 0) {
            guard let line = String(bytes: record, encoding: .utf8), let tab = line.firstIndex(of: "\t") else {
                continue
            }
            let fields = line[..<tab].split(separator: " ")
            let path = String(line[line.index(after: tab)...])
            paths.append(path)
            if fields.count == 3, fields[0] == "160000" {
                try exportSubmodule(path: path, commit: String(fields[1]), into: trimmed, report: &report)
            }
        }
        let collisions = Dictionary(grouping: paths) { $0.lowercased() }.values.filter { $0.count > 1 }
        report.caseCollisions = (collisions.map { $0.sorted() } + report.caseCollisions).sorted { $0[0] < $1[0] }
        return report
    }

    /// SW-8: writes only the files of `commit` under `prefixes` (repository-relative
    /// directories or files) into `directory`, which is the repository root's counterpart, with
    /// fresh modification times. A gitlink under a prefix is not written; it is reported, since
    /// an overlay cannot carry it (EX-3). Returns the paths written and the gitlinks, sorted.
    public func export(
        _ commit: String, to directory: String, paths prefixes: [String]
    ) throws -> (written: [String], gitlinks: [String]) {
        try rejectOptionLike(commit, in: ["read-tree", commit])
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let trimmed = directory.hasSuffix("/") ? String(directory.dropLast()) : directory
        let index = trimmed + ".td-review-paths-index"
        let list = trimmed + ".td-review-paths-list"
        defer {
            try? FileManager.default.removeItem(atPath: index)
            try? FileManager.default.removeItem(atPath: list)
        }
        _ = try GitProcess.checked(["-C", root, "read-tree", "--end-of-options", commit], indexFile: index)
        let staged = try GitProcess.checked(["-C", root, "ls-files", "--stage", "-z"], indexFile: index)
        var written: [String] = []
        var gitlinks: [String] = []
        for record in staged.split(separator: 0) {
            guard let line = String(bytes: record, encoding: .utf8), let tab = line.firstIndex(of: "\t") else {
                continue
            }
            let path = String(line[line.index(after: tab)...])
            guard prefixes.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) else {
                continue
            }
            if line[..<tab].split(separator: " ").first == "160000" {
                gitlinks.append(path)
            } else {
                written.append(path)
            }
        }
        guard !written.isEmpty else {
            return ([], gitlinks.sorted())
        }
        var input = Data()
        for path in written {
            input.append(Data(path.utf8))
            input.append(0)
        }
        try input.write(to: URL(fileURLWithPath: list))
        _ = try GitProcess.checked(
            ["-C", root, "checkout-index", "--force", "-z", "--stdin", "--prefix=\(trimmed)/"],
            standardInput: URL(fileURLWithPath: list), indexFile: index
        )
        return (written.sorted(), gitlinks.sorted())
    }

    /// Writes the submodule at `path` from `<root>/<path>` when its repository has `commit`.
    private func exportSubmodule(
        path: String, commit: String, into directory: String, report: inout ExportReport
    ) throws {
        let repository = Self(root: URL(fileURLWithPath: root).appendingPathComponent(path).path)
        let hasRepository = FileManager.default.fileExists(atPath: repository.root + "/.git")
        guard hasRepository, (try? repository.commitExists(commit)) == true else {
            report.missingSubmodules.append(path)
            return
        }
        let nested = try repository.export(commit, to: directory + "/" + path)
        report.caseCollisions += nested.caseCollisions.map { $0.map { path + "/" + $0 } }
        report.missingSubmodules += nested.missingSubmodules.map { path + "/" + $0 }
        report.writtenSubmodules.append(path)
        report.writtenSubmodules += nested.writtenSubmodules.map { path + "/" + $0 }
    }

    /// EX-3: the gitlinks (submodules) of `commit` at or under `prefixes`, repository-relative,
    /// sorted. An overlay cannot swap a submodule, so it checks before touching a workspace.
    public func gitlinks(_ commit: String, under prefixes: [String]) throws -> [String] {
        try rejectOptionLike(commit, in: ["ls-tree", commit])
        let arguments = ["-C", root, "ls-tree", "-r", "-z", "--full-tree", "--end-of-options", commit]
        let listing = try GitProcess.checked(arguments)
        var links: [String] = []
        for record in listing.split(separator: 0) {
            guard let line = String(bytes: record, encoding: .utf8), let tab = line.firstIndex(of: "\t"),
                  line[..<tab].split(separator: " ").dropFirst().first == "commit" else {
                continue
            }
            let path = String(line[line.index(after: tab)...])
            if prefixes.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
                links.append(path)
            }
        }
        return links.sorted()
    }
}
