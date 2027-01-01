import TDReviewCore

/// The result of `corpus fetch` for one draw: per repository, the clone and every drawn pull
/// request's missing and unfetched objects. Not written to the corpus: the clones are local state.
public struct FetchReport: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The repositories with drawn pull requests, in the draw's rank order.
    public var repositories: [FetchedRepository]

    /// Pull requests with a commit or submodule commit the remote does not have: a fact about the pull
    /// request, so one whose fetch failed is not among them.
    public var pullRequestsMissingObjects: [FetchedPullRequest] {
        repositories.flatMap(\.pullRequests).filter { !$0.missingCommits.isEmpty || !$0.missingSubmodules.isEmpty }
    }

    /// Repositories that could not be cloned or fetched, after the retries.
    public var unfetchedRepositories: [FetchedRepository] {
        repositories.filter { $0.action == .failed }
    }

    /// Pull requests of the other repositories with an object whose fetch got no answer.
    public var unfetchedPullRequests: [FetchedPullRequest] {
        repositories.flatMap(\.pullRequests).filter { !$0.unfetched.isEmpty }
    }

    /// The command's exit status: ``ExitStatus/partial`` when anything could not be fetched. An object the
    /// remote does not have is an answer, so it does not count.
    public var exitStatus: ExitStatus {
        unfetchedRepositories.isEmpty && unfetchedPullRequests.isEmpty ? .completed : .partial
    }

    /// One line per repository, then one per pull request with missing objects and one per pull request
    /// with unfetched ones, for the command line.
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
                if !pullRequest.unfetched.isEmpty {
                    output.append("  \(pullRequest.id): not fetched \(pullRequest.unfetched.joined(separator: ", "))"
                        + (pullRequest.detail.map { ": \($0)" } ?? ""))
                }
            }
        }
        return output
    }
}
