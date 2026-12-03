/// The result of `corpus fetch` for one draw: per repository, the clone and every drawn pull
/// request's missing objects. Not written to the corpus: the clones are local state.
public struct FetchReport: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The repositories with drawn pull requests, in the draw's rank order.
    public var repositories: [FetchedRepository]

    /// Pull requests with a missing commit or submodule commit, or whose repository failed.
    public var incompletePullRequests: Int {
        repositories.reduce(0) { total, repository in
            total + repository.pullRequests.count { pullRequest in
                repository.action == .failed || !pullRequest.missingCommits.isEmpty
                    || !pullRequest.missingSubmodules.isEmpty
            }
        }
    }

    /// One line per repository, then one per incomplete pull request, for the command line.
    public var lines: [String] {
        var output: [String] = []
        for repository in repositories {
            let fetched = repository.pullRequests.count(where: \.pullRef)
            var line = "\(repository.nameWithOwner) (\(repository.databaseId)): \(repository.action.rawValue), "
                + "\(fetched) of \(repository.pullRequests.count) pull-request heads fetched"
            if let detail = repository.detail {
                line += ": \(detail)"
            }
            output.append(line)
            for pullRequest in repository.pullRequests {
                let missing = pullRequest.missingCommits + pullRequest.missingSubmodules
                if !missing.isEmpty {
                    output.append("  \(pullRequest.id): missing \(missing.joined(separator: ", "))")
                }
            }
        }
        return output
    }
}
