import Foundation

/// IN-1, RP-8, D24: a `--base` or `--head` value that does not name a commit. A usage error:
/// the CLI prints it and exits 2.
public struct InvalidRevisionError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The option the value came from, e.g. `--base`.
    public var option: String
    /// The value as given.
    public var value: String
    /// What git said, trimmed; printed as a second line when not empty.
    public var gitMessage: String

    public init(option: String, value: String, gitMessage: String) {
        self.option = option
        self.value = value
        self.gitMessage = gitMessage
    }

    /// `--base 'nosuchrev' does not name a commit`, then git's message on its own line.
    public var description: String {
        "\(option) '\(value)' does not name a commit" + (gitMessage.isEmpty ? "" : "\n\(gitMessage)")
    }
}

/// The base and head commits a run compares, and how each was chosen (IN-1).
public struct RevisionSelection: Hashable, Sendable {
    /// Full SHA of the base commit.
    public var base: String
    /// How the base was chosen, e.g. `merge-base of HEAD and main` or `given: v1.2`. Printed in the header.
    public var baseSelection: String
    /// Full SHA of the head commit.
    public var head: String
    /// How the head was chosen: `HEAD` by default, else `given: <rev>`.
    public var headSelection: String
    /// E134: what to say when the base isn't the commit where the head's branch started. The report opens with it.
    public var baseWarnings: [String] = []

    /// A selection that is already resolved.
    public init(base: String, baseSelection: String, head: String, headSelection: String) {
        self.base = base
        self.baseSelection = baseSelection
        self.head = head
        self.headSelection = headSelection
    }

    /// IN-1: resolves `--head` (default `HEAD`) and `--base` (default
    /// `merge-base(head, default branch)`) to commit SHAs. A given value that does not name a
    /// commit throws ``InvalidRevisionError`` naming its option (D24); other git failures
    /// throw ``GitError``. Without a base to compare with, it throws ``MissingBaseError`` (E134).
    public static func resolve(in repository: GitRepository, base: String?, head: String?) throws -> Self {
        let headRev = head ?? "HEAD"
        let headSHA = try commit(headRev, option: head == nil ? nil : "--head", in: repository)
        let headLabel = head.map { "given: \($0)" } ?? "HEAD"

        let check = BaseCheck(repository: repository, headName: headRev, head: headSHA)

        if let givenBase = base {
            let baseSHA = try commit(givenBase, option: "--base", in: repository)
            var selection = Self(
                base: baseSHA, baseSelection: "given: \(givenBase)", head: headSHA, headSelection: headLabel
            )
            selection.baseWarnings = try check.warnings(givenBase: baseSHA, name: givenBase)
            return selection
        }
        guard let branch = try repository.defaultBranchIfAny() else {
            throw try check.noDefaultBranch()
        }
        let start = try check.start(from: branch)
        var selection = Self(
            base: start, baseSelection: "merge-base of \(headRev) and \(branch)", head: headSHA,
            headSelection: headLabel
        )
        selection.baseWarnings = try check.warnings(defaultBase: start, branch: branch)
        return selection
    }

    /// The commit `revision` names. When it came from `option`, a git failure is rethrown as an
    /// ``InvalidRevisionError`` that names the option and keeps git's message.
    private static func commit(_ revision: String, option: String?, in repository: GitRepository) throws -> String {
        do {
            return try repository.resolveCommit(revision)
        } catch let error as GitError {
            guard let option else { throw error }
            let message = error.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw InvalidRevisionError(
                option: option,
                value: revision,
                gitMessage: message.isEmpty ? error.description : message
            )
        }
    }
}
