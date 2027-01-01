import Foundation
import TDReviewCore

/// A throwaway git repository with the copies of `.td-review.yml` a scenario describes, read as every TD-Review command
/// reads them: `RevisionSelection` finds the base commit and `ConfigLoader` picks the file (E57).
struct ConfigRepository {
    /// The pull request's branch. Its base is where it left main (IN-1).
    private static let branch = "pull-request"
    /// The tag on the commit the branch left main at.
    private static let branchPoint = "branch-point"
    /// The commits as the scenarios name them, by the tag or branch they are at. A real commit's name depends on
    /// what is in it.
    private static let shownNames = [branchPoint: "3f1c2ab", "main": "9d04e6b"]

    private let files: ConfigFiles
    private let root: URL

    private var package: URL {
        files.package.isEmpty ? root : root.appendingPathComponent(files.package, isDirectory: true)
    }

    /// The configuration TD-Review reads from a repository with `files`, given `--base` and `--config` if they are not
    /// nil. The head is named, as with `--head`, so the checkout may have uncommitted changes (D17). The commit the
    /// branch left main at reads 3f1c2ab, a later one on main 9d04e6b, and a file in the package directory its name.
    ///
    /// - Throws: `ConfigError` for a file TD-Review refuses; `GitError` when the repository can't be made or read.
    static func load(_ files: ConfigFiles, base: String?, config: String?) throws -> ConfigLoader.Loaded {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-specs-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = Self(files: files, root: directory)
        try repository.create()
        return try repository.load(base: base, config: config)
    }

    private func load(base: String?, config: String?) throws -> ConfigLoader.Loaded {
        let repository = GitRepository(root: root.path)
        let selection = try RevisionSelection.resolve(in: repository, base: base, head: Self.branch)
        let names = try shownNames(in: repository)
        do {
            var loaded = try ConfigLoader.load(
                repository: repository, base: selection.base, head: selection.head, packagePrefix: files.package,
                explicitPath: config.map { package.appendingPathComponent($0).path }
            )
            loaded.file = shown(loaded.file, names)
            return loaded
        } catch let error as ConfigError {
            throw ConfigError(origin: shown(error.origin, names), message: error.message, line: error.line)
        }
    }

    /// What each commit a scenario can name is called there, by the seven characters TD-Review prints of it.
    private func shownNames(in repository: GitRepository) throws -> [String: String] {
        var names: [String: String] = [:]
        for (revision, name) in Self.shownNames where revision != "main" || files.main != nil {
            names[String(try repository.resolveCommit(revision).prefix(name.count))] = name
        }
        return names
    }

    private func shown(_ file: ConfigFile, _ names: [String: String]) -> ConfigFile {
        switch file {
        case let .base(path, commit): .base(path: path, commit: shown(commit, names))
        case .explicit(let path): .explicit(path: shown(path, names))
        case let .none(path, commit): .none(path: path, commit: shown(commit, names))
        }
    }

    /// `text` with the commits' names and the package directory's path as the scenarios write them. Any other
    /// commit, such as the pull request's, keeps its real name, so a scenario fails if TD-Review names one.
    private func shown(_ text: String, _ names: [String: String]) -> String {
        names.reduce(text.replacingOccurrences(of: package.path + "/", with: "")) { result, name in
            result.replacingOccurrences(of: name.key, with: name.value)
        }
    }

    /// The commits, and a checkout of the pull request's last one with the uncommitted files in it.
    private func create() throws {
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        try ThrowawayGit.run(["init", "--quiet", "-b", "main"], in: root)
        let head = files.head ?? files.base
        var history = commit(files.base, on: "main", mark: 1) + commit(head, on: Self.branch, mark: 2, parent: 1)
        history += ThrowawayGit.reset("refs/tags/\(Self.branchPoint)", to: 1)
        if let main = files.main {
            history += commit(main, on: "main", mark: 3, parent: 1)
        }
        try ThrowawayGit.run(["fast-import", "--quiet"], in: root, input: history)
        var checkout = files.uncommitted
        checkout[ConfigLoader.fileName] = checkout[ConfigLoader.fileName] ?? head?.text
        checkout[ConfigLoader.formerFileName] = checkout[ConfigLoader.formerFileName] ?? files.former
        for (name, text) in checkout {
            try Data(text.utf8).write(to: package.appendingPathComponent(name))
        }
    }

    /// One commit whose only files are its copies of `.td-review.yml`, and of the one with the former name.
    private func commit(_ copy: ConfigFiles.Copy?, on branch: String, mark: Int, parent: Int? = nil) -> String {
        let directory = files.package.isEmpty ? "" : files.package + "/"
        var texts: [String: String] = [:]
        texts[ConfigLoader.fileName] = files.atRoot
        texts[directory + ConfigLoader.fileName] = copy?.text
        texts[directory + ConfigLoader.formerFileName] = files.former
        return ThrowawayGit.commit(texts, on: "refs/heads/\(branch)", mark: mark, parent: parent)
    }
}
