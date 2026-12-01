import Foundation

/// Read-only access to a git repository, language-neutral (IN-1, IN-3).
///
/// NFR-4: nothing here modifies the checkout or runs a command that writes. Trees and
/// blobs are read from committed objects (`ls-tree`, `cat-file`); `status` runs with
/// `GIT_OPTIONAL_LOCKS=0` so it never rewrites the index. Every call runs
/// `/usr/bin/env git -C <root> ...`.
///
/// The PRD's integrity limit for untrusted steps (NFR-8) does not apply here: no code from
/// the repository runs, only git itself (a configured fsmonitor hook is switched off).
public struct GitRepository: Hashable, Sendable {
    /// The top-level directory of the working tree, as `git rev-parse --show-toplevel` prints it.
    public let root: String

    /// A repository whose top-level directory is `root`. ``discover(containing:)`` finds it from any path.
    public init(root: String) {
        self.root = root
    }

    /// The repository that contains `path` (`git rev-parse --show-toplevel`).
    public static func discover(containing path: String) throws -> Self {
        // Finding 16: a path is kept exactly as git prints it, minus the newline.
        let topLevel = try GitProcess.pathLine(["-C", path, "rev-parse", "--show-toplevel"])
        guard !topLevel.isEmpty else {
            throw GitError(
                command: ["-C", path, "rev-parse", "--show-toplevel"],
                exitStatus: 0,
                stderr: "no working tree found"
            )
        }
        return Self(root: topLevel)
    }

    /// The directory's path relative to ``root``, without a trailing slash; empty for the root itself
    /// (`git rev-parse --show-prefix`, which resolves symbolic links the same way git does).
    public func relativePrefix(of directory: String) throws -> String {
        let prefix = try GitProcess.pathLine(["-C", directory, "rev-parse", "--show-prefix"])
        return ChangedPathDiff.normalisedPrefix(prefix)
    }

    /// The full SHA of the commit `rev` names (`rev-parse --verify --end-of-options <rev>^{commit}`).
    public func resolveCommit(_ rev: String) throws -> String {
        try git(["rev-parse", "--verify", "--end-of-options", "\(rev)^{commit}"])
    }

    /// IN-1: the default branch, as a name `resolveCommit` accepts.
    ///
    /// The target of `refs/remotes/origin/HEAD` when it is set and resolves (e.g. `origin/main`),
    /// else the first of `main`, `master`, `origin/main`, `origin/master` that exists.
    /// Throws ``GitError`` when none does.
    public func defaultBranch() throws -> String {
        let command = ["-C", root, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD"]
        let originHead = try GitProcess.run(command)
        if originHead.exitStatus == 0 {
            let target = GitProcess.dropOneTrailingNewline(try GitProcess.text(originHead.stdout, command: command))
            if !target.isEmpty, try commitExists(target) {
                return target.hasPrefix("refs/remotes/") ? String(target.dropFirst("refs/remotes/".count)) : target
            }
        }
        let candidates = [
            ("main", "refs/heads/main"),
            ("master", "refs/heads/master"),
            ("origin/main", "refs/remotes/origin/main"),
            ("origin/master", "refs/remotes/origin/master"),
        ]
        for (name, ref) in candidates where try commitExists(ref) {
            return name
        }
        throw GitError(
            command: command,
            exitStatus: originHead.exitStatus,
            stderr: "no default branch: refs/remotes/origin/HEAD is not set and neither main nor master exists"
        )
    }

    /// The best common ancestor of two revisions (`git merge-base`). Both are resolved first.
    public func mergeBase(_ first: String, _ second: String) throws -> String {
        let firstSHA = try resolveCommit(first)
        let secondSHA = try resolveCommit(second)
        return try git(["merge-base", firstSHA, secondSHA])
    }

    /// IN-3: tracked paths with uncommitted changes, staged or not, relative to ``root``, sorted.
    /// Untracked files are not reported (`status --porcelain=v1 -z --untracked-files=no`).
    /// Both sides of a rename are listed. Submodules are ignored (`--ignore-submodules=all`):
    /// classification never reads a submodule, so its state cannot change the result
    /// (finding 21). A path that is not UTF-8 is spelled with octal escapes (D22).
    public func dirtyTrackedPaths() throws -> [String] {
        let command = ["-C", root, "status", "--porcelain=v1", "-z", "--untracked-files=no", "--ignore-submodules=all"]
        let data = try GitProcess.checked(command)
        var paths: Set<String> = []
        var records = GitProcess.pathRecords(data)[...]
        while let record = records.popFirst() {
            guard record.count > 3 else { continue }
            let status = record.prefix(2)
            paths.insert(String(record.dropFirst(3)))
            // `-z` writes a rename or copy as `XY to\0from\0`.
            if status.contains("R") || status.contains("C"), let source = records.popFirst() {
                paths.insert(source)
            }
        }
        return paths.sorted()
    }

    /// Blob SHAs of the files in `commit` under `prefix`, keyed by path relative to ``root``.
    /// The same as ``tree(at:under:)``'s ``TreeListing/blobs``.
    public func blobs(at commit: String, under prefix: String) throws -> [String: String] {
        try tree(at: commit, under: prefix).blobs
    }

    /// The files in `commit` under `prefix` (`ls-tree -r -z --full-tree <commit> -- <prefix>`),
    /// keyed by path relative to ``root``. An empty `prefix` reads the whole tree. Submodule
    /// commits are skipped.
    ///
    /// D20: a symbolic link (mode `120000`) is resolved within the same tree, relative to its
    /// directory, up to 8 hops, and maps to its target's blob under the link's own path; a
    /// link to a directory contributes every file under that directory, under the link's path
    /// (cycles guarded). One that cannot be resolved is left out and listed in
    /// ``TreeListing/unresolvedSymlinks``; a link to its own directory or an ancestor of it (the
    /// repository root included) is never expanded and is listed in
    /// ``TreeListing/enclosingSymlinks``.
    /// D22: a path that is not valid UTF-8 is spelled with octal escapes (``PathSpelling``) and
    /// listed in ``TreeListing/undecodablePaths``; its links are not followed.
    public func tree(at commit: String, under prefix: String) throws -> TreeListing {
        let normalised = ChangedPathDiff.normalisedPrefix(prefix)
        let entries = try treeEntries(at: commit, under: normalised)

        var blobs: [String: String] = [:]
        var links: [String] = []
        var undecodable: Set<String> = []
        for entry in entries where entry.type == "blob" {
            guard normalised.isEmpty || entry.path.hasPrefix(normalised + "/") else { continue }
            if !entry.isValidUTF8 {
                undecodable.insert(entry.path)
                blobs[entry.path] = entry.sha
            } else if entry.isSymlink {
                links.append(entry.path)
            } else {
                blobs[entry.path] = entry.sha
            }
        }
        guard !links.isEmpty else {
            return TreeListing(blobs: blobs, undecodablePaths: undecodable.sorted())
        }

        // A link may point anywhere in the tree, so resolution reads the whole tree.
        let whole = normalised.isEmpty ? entries : try treeEntries(at: commit, under: "")
        let resolver = try symlinkResolver(for: whole)
        var unresolved: [String] = []
        var enclosing: [String] = []
        for path in links.sorted() {
            switch resolver.expand(path) {
            case let .files(files):
                blobs.merge(files) { existing, _ in existing }

            case .enclosingDirectory:
                enclosing.append(path)

            case .unresolved:
                unresolved.append(path)
            }
        }
        return TreeListing(
            blobs: blobs,
            unresolvedSymlinks: unresolved,
            enclosingSymlinks: enclosing,
            undecodablePaths: undecodable.sorted()
        )
    }

    /// The contents of each blob, keyed by its full SHA as given (`git cat-file --batch`).
    /// Throws ``GitError`` for a SHA that is not a full object name or not a blob in the repository.
    ///
    /// The SHAs go to git through a temporary file on standard input, never a pipe this
    /// process writes to, so a large output cannot deadlock. Duplicates are read once.
    public func contents(ofBlobs shas: [String]) throws -> [String: Data] {
        let unique = Set(shas).sorted()
        guard !unique.isEmpty else { return [:] }
        let arguments = ["-C", root, "cat-file", "--batch"]
        for sha in unique where !Self.isObjectName(sha) {
            throw GitError(command: arguments, exitStatus: 0, stderr: "not an object name: \(sha)")
        }

        let inputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("revid-git-stdin-\(UUID().uuidString)")
        try Data(unique.map { $0 + "\n" }.joined().utf8).write(to: inputURL)
        defer { try? FileManager.default.removeItem(at: inputURL) }

        let data = try GitProcess.checked(arguments, standardInput: inputURL)
        return try CatFileBatchParser.parse(data, command: arguments)
    }

    /// One `ls-tree` record: `<mode> SP <type> SP <object> TAB <path>`.
    private struct TreeEntry {
        var mode: String
        var type: String
        var sha: String
        /// Spelled with octal escapes when ``isValidUTF8`` is false (D22, ``PathSpelling``).
        var path: String
        var isValidUTF8: Bool

        var isSymlink: Bool { mode == "120000" }
    }

    /// Every record of `ls-tree -r -z --full-tree <commit> -- [prefix]`.
    private func treeEntries(at commit: String, under prefix: String) throws -> [TreeEntry] {
        let pathspec = prefix.isEmpty ? [] : [prefix]
        let command = ["-C", root, "ls-tree", "-r", "-z", "--full-tree", commit, "--"] + pathspec
        try rejectOptionLike(commit, in: command)
        let data = try GitProcess.checked(command)
        return try GitProcess.nulSeparatedRawRecords(data).map { record in
            guard let tab = record.firstIndex(of: UInt8(ascii: "\t")) else {
                let text = LossyUTF8.decode(record)
                throw GitError(command: command, exitStatus: 0, stderr: "unexpected ls-tree record: \(text)")
            }
            let header = try GitProcess.text(record[..<tab], command: command)
            let fields = header.split(separator: " ")
            guard fields.count == 3 else {
                throw GitError(command: command, exitStatus: 0, stderr: "unexpected ls-tree record: \(header)")
            }
            let path = PathSpelling.spell(record[record.index(after: tab)...])
            return TreeEntry(
                mode: String(fields[0]),
                type: String(fields[1]),
                sha: String(fields[2]),
                path: path.text,
                isValidUTF8: path.isValidUTF8
            )
        }
    }

    /// A resolver over the regular files and links of a whole tree; link texts are read with
    /// one `cat-file --batch` call. A link whose text is not UTF-8 never resolves.
    private func symlinkResolver(for entries: [TreeEntry]) throws -> SymlinkResolver {
        var files: [String: String] = [:]
        var linkSHAs: [String: String] = [:]
        for entry in entries where entry.type == "blob" && entry.isValidUTF8 {
            if entry.isSymlink {
                linkSHAs[entry.path] = entry.sha
            } else {
                files[entry.path] = entry.sha
            }
        }
        let texts = try contents(ofBlobs: Array(linkSHAs.values))
        let links = linkSHAs.compactMapValues { sha in texts[sha].flatMap { String(bytes: $0, encoding: .utf8) } }
        return SymlinkResolver(files: files, links: links)
    }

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
        let index = trimmed + ".revid-index"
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

    private func git(_ arguments: [String]) throws -> String {
        try GitProcess.line(["-C", root] + arguments)
    }

    /// Whether `ref` names an existing commit.
    private func commitExists(_ ref: String) throws -> Bool {
        let output = try GitProcess.run(
            ["-C", root, "rev-parse", "--verify", "--quiet", "--end-of-options", "\(ref)^{commit}"]
        )
        return output.exitStatus == 0
    }

    /// Refuses a revision that git would read as an option.
    private func rejectOptionLike(_ rev: String, in command: [String]) throws {
        guard !rev.hasPrefix("-") else {
            throw GitError(command: command, exitStatus: 0, stderr: "revision must not start with '-': \(rev)")
        }
    }

    /// A full SHA-1 (40) or SHA-256 (64) object name in hexadecimal.
    private static func isObjectName(_ text: String) -> Bool {
        (text.count == 40 || text.count == 64) && text.allSatisfy(\.isHexDigit)
    }
}
