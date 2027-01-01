/// E128: what the pull request does to the known-flaky list.
extension ConfigLoader {
    /// The three versions of `.td-review.yml` that say what the pull request does to it. A `nil` blob: that commit has
    /// no such file.
    struct ListVersions {
        var path: String
        /// Whether the file the pull request started from is known: git finds the commit it branched off (not in a
        /// shallow clone, say), and if there are several, they have the same file.
        var hasFork: Bool
        /// At that commit, which is the base unless `--base` names another.
        var fork: String?
        var base: String?
        var head: String?
    }

    /// Longest error text a warning quotes: the parser's messages repeat the line, which can be any length.
    private static let errorLimit = 300

    /// Adds the pull request's change to the list to `loaded`, or a warning that says why it isn't known.
    ///
    /// - Throws: ``GitError``. A file TD-Review can't use is a warning: the run doesn't read it (E57).
    static func compareLists(
        _ versions: ListVersions, in repository: GitRepository, into loaded: inout Loaded
    ) throws {
        let path = ClassificationTextQuoting.quoted(versions.path)
        // The pull request leaves the file alone, and only the base has changed it since.
        if versions.hasFork, versions.fork == versions.head {
            return
        }
        let base = loaded.config.knownFlaky
        do {
            let head = try pullRequestList(versions.head, in: repository, origin: "\(path) at head")
            var fork = versions.hasFork && versions.fork == versions.base ? base : nil
            if versions.hasFork, fork == nil {
                fork = try? pullRequestList(versions.fork, in: repository, origin: path)
            }
            loaded.knownFlakyChange = KnownFlakyChange(fork: fork ?? base, base: base, head: head)
            if fork == nil, !loaded.knownFlakyChange.isEmpty {
                loaded.addQuoted("TD-Review can't tell which known-flaky list the PR started from, so it compares "
                    + "the PR's list with the base commit's, and a difference may be the base's change, not the PR's")
            }
        } catch let refusal as RefusedList {
            loaded.addQuoted("TD-Review doesn't say which tests the PR lists as known flaky: \(path) at head "
                + refusal.reason)
        } catch let error as ConfigError {
            // Git merges the two versions if the base has changed the file too, and may leave the mistake out.
            let isMergedAsItIs = versions.hasFork && versions.fork == versions.base
            let consequence = isMergedAsItIs ? ", and once it is merged as it is, TD-Review stops at this file" : ""
            loaded.addQuoted("TD-Review can't use the PR's \(path), so it can't say which tests the PR lists as "
                + "known flaky\(consequence): "
                + ClassificationTextQuoting.quoted(error.description.shortened(to: errorLimit)))
        }
    }

    /// The list of a file that no one has reviewed yet, read within ``PullRequestConfig``'s limits.
    private static func pullRequestList(
        _ blob: String?, in repository: GitRepository, origin: String
    ) throws -> [String] {
        guard let blob else {
            return []
        }
        let data = try contents(blob, in: repository)
        if let reason = PullRequestConfig.refusal(data) {
            throw RefusedList(reason: reason)
        }
        return try parse(data, origin: origin, repeatSearches: PullRequestConfig.repeatSearches).knownFlaky
    }

    private struct RefusedList: Error {
        var reason: String
    }
}

private extension ConfigLoader.Loaded {
    mutating func addQuoted(_ warning: String) {
        warnings.append(warning)
        quotedWarnings.insert(warning)
    }
}
