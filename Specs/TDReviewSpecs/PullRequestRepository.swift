import Foundation
import Gherkin
import TDReviewCore

/// A throwaway git repository with a pull request's files, for the steps that need real commits: the judged pull
/// request and the built command. The branch `pull-request` is checked out.
struct PullRequestRepository {
    /// The pull request's branch.
    static let branch = "pull-request"
    /// The commits as the scenarios name them, by the tags they get here. A real commit's name depends on what is in
    /// it. ``ConfigRepository`` calls the first two the same.
    private static let shownNames = [
        "refs/specs/base": "3f1c2ab", "refs/specs/main": "9d04e6b", "refs/specs/head": "7a44e10",
    ]

    let files: PullRequestFiles
    /// A folder for this scenario alone: the repository, and what a step puts beside it. The command under test has
    /// it for its temporary directory.
    let folder: URL
    /// What each commit is called in a scenario, by its real name.
    private var names: [(real: String, shown: String)] = []

    /// The repository's root.
    var root: URL { folder.appendingPathComponent("Ledger", isDirectory: true) }

    /// The package's folder in it.
    var package: URL {
        files.package.isEmpty ? root : root.appendingPathComponent(files.package, isDirectory: true)
    }

    /// Makes the repository. It is removed again whether `body` throws or not.
    static func with<Result>(_ files: PullRequestFiles, _ body: (Self) throws -> Result) throws -> Result {
        // One folder of the system's temporary directory. Its name has no slash, as the command's temporary directory
        // is named by a suffix that can't have one.
        _ = removedOldFolders
        let place = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-specs-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: place) }
        var repository = Self(files: files, folder: place)
        try repository.create()
        return try body(repository)
    }

    private init(files: PullRequestFiles, folder: URL) {
        self.files = files
        self.folder = folder
    }

    /// Removes the folders of runs that were stopped, once in a run: nothing else would. No scenario takes an hour.
    private static let removedOldFolders: Void = {
        let old = Date(timeIntervalSinceNow: -3_600)
        let folders = try? FileManager.default.contentsOfDirectory(
            at: FileManager.default.temporaryDirectory, includingPropertiesForKeys: [.contentModificationDateKey]
        )
        for left in folders ?? [] where left.lastPathComponent.hasPrefix("td-review-specs-") {
            let changed = try? left.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let changed, changed < old {
                try? FileManager.default.removeItem(at: left)
            }
        }
    }()

    /// `text` with the commits, the repository and the temporary directory as the scenarios write them: 3f1c2ab for
    /// the base commit, /work/Ledger and /tmp.
    func shown(_ text: String) -> String {
        var result = text
        for (real, name) in names {
            // Whole, as an arm's key shows it, and as `git log --oneline` does.
            for length in [real.count, 12, 7] {
                result = result.replacingOccurrences(of: String(real.prefix(length)), with: name)
            }
        }
        // Git and the shell print the folder with its links followed, which adds /private on macOS.
        for prefix in ["/private", ""] {
            result = result.replacingOccurrences(of: prefix + root.path, with: "/work/Ledger")
                .replacingOccurrences(of: prefix + folder.path, with: "/tmp")
        }
        return result
    }

    /// Every file of the repository, `.git` and its index included, with its text.
    func snapshot() -> [String: Data] {
        var found: [String: Data] = [:]
        let every = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) ?? .init()
        for case let file as URL in every {
            if let data = try? Data(contentsOf: file) {
                found[file.pathComponents.dropFirst(root.pathComponents.count).joined(separator: "/")] = data
            }
        }
        return found
    }

    // MARK: - Making it

    private mutating func create() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try ThrowawayGit.run(["init", "--quiet", "-b", Self.branch], in: root)
        try ThrowawayGit.run(["fast-import", "--quiet"], in: root, input: try history())
        let refs = try ThrowawayGit.run(["for-each-ref", "--format=%(refname) %(objectname)", "refs/specs"], in: root)
        names = (String(bytes: refs, encoding: .utf8) ?? "").split(separator: "\n").compactMap { line in
            let words = line.split(separator: " ").map(String.init)
            return Self.shownNames[words[0]].map { (real: words[1], shown: $0) }
        }
        if files.origin == .shallowClone {
            try cloneLastCommit()
        } else {
            try ThrowawayGit.run(["reset", "--quiet", "--hard"], in: root)
        }
        try configure()
        try leaveCheckoutFiles()
    }

    /// The commits: the base, main's later one if it has one, and the pull request's if it changes anything.
    private func history() throws -> String {
        let (base, main, head) = (try files.base(), try files.main(), try files.head())
        let isFork = files.origin == .staleFork
        let mainRef = isFork ? "refs/remotes/upstream/\(files.mainBranch)" : "refs/heads/\(files.mainBranch)"
        var history = ThrowawayGit.commit(base, on: mainRef, mark: 1)
        var parent = 1
        if let main {
            history += ThrowawayGit.commit(main, on: mainRef, mark: 2, parent: 1)
            history += ThrowawayGit.reset("refs/specs/main", to: 2)
            parent = isFork ? 2 : 1
        }
        var last = parent
        if head != (isFork ? main : base) {
            history += ThrowawayGit.commit(head, on: "refs/heads/\(Self.branch)", mark: 3, parent: parent)
            last = 3
        }
        history += ThrowawayGit.reset("refs/heads/\(Self.branch)", to: last)
        history += ThrowawayGit.reset("refs/specs/base", to: 1) + ThrowawayGit.reset("refs/specs/head", to: last)
        if isFork {
            for ref in ["refs/remotes/origin/\(files.mainBranch)", "refs/heads/\(files.mainBranch)"] {
                history += ThrowawayGit.reset(ref, to: 1)
            }
        }
        return history
    }

    /// Puts a clone of the branch's last commit in the repository's place.
    private func cloneLastCommit() throws {
        let source = folder.appendingPathComponent("origin", isDirectory: true)
        try FileManager.default.moveItem(at: root, to: source)
        // As on a server, whose HEAD is main. Otherwise git 2.43 gives the clone this branch as its default.
        try ThrowawayGit.run(["symbolic-ref", "HEAD", "refs/heads/\(files.mainBranch)"], in: source)
        let clone = ["clone", "--quiet", "--depth", "1", "--branch", Self.branch]
        try ThrowawayGit.run(clone + ["file://\(source.path)", root.path], in: folder)
    }

    /// The settings a real checkout has: who commits, and for a fork its remotes and the branch's.
    private func configure() throws {
        var settings = "[user]\n\tname = TDReview Specs\n\temail = td-review-specs@example.invalid\n"
        if files.origin == .staleFork {
            for (remote, owner) in [("origin", "contributor"), ("upstream", "ledger")] {
                settings += "[remote \"\(remote)\"]\n\turl = https://git.example.invalid/\(owner)/ledger.git\n"
                settings += "\tfetch = +refs/heads/*:refs/remotes/\(remote)/*\n"
            }
            settings += "[branch \"\(Self.branch)\"]\n\tremote = upstream\n\tmerge = refs/heads/\(files.mainBranch)\n"
            try ThrowawayGit.run(
                ["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/\(files.mainBranch)"], in: root
            )
        }
        let handle = try FileHandle(forWritingTo: root.appendingPathComponent(".git/config"))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(settings.utf8))
    }

    private func leaveCheckoutFiles() throws {
        let head = try files.head()
        for file in files.checkout {
            switch file.state {
            case .edited:
                try expect(
                    head[file.path].map { $0 != file.text } ?? false,
                    "\(file.path) isn't edited: the last commit hasn't the file, or has it with this text."
                )

            case .staged:
                try expect(head[file.path] != file.text, "The last commit has \(file.path) with this text already.")

            case .untracked:
                try expect(head[file.path] == nil, "The last commit has \(file.path), so git tracks it: it is edited.")
            }
            let place = root.appendingPathComponent(file.path)
            try FileManager.default.createDirectory(
                at: place.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try Data(file.text.utf8).write(to: place)
            if file.state == .staged {
                try ThrowawayGit.run(["add", "--force", "--", file.path], in: root)
            }
        }
    }
}
