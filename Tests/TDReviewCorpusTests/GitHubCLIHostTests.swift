import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("The gh host retries HTTP 502 and secondary rate limits, at most 5 tries")
struct GitHubCLIHostTests {
    private static let badGateway = CommandOutput(
        exitStatus: 1, stdout: Data(), stderr: "gh: HTTP 502: Bad Gateway (https://api.github.com/graphql)\n"
    )
    private static let success = CommandOutput(exitStatus: 0, stdout: Data(#"{"data":{}}"#.utf8), stderr: "")

    private final class Pauses {
        var seconds: [Int] = []
    }

    private struct Harness {
        let host: GitHubCLIHost
        let runner: FakeCommandRunner
        let pauses: Pauses

        init(_ outputs: [CommandOutput]) {
            let fakeRunner = FakeCommandRunner(outputs)
            let recorded = Pauses()
            host = GitHubCLIHost(runner: fakeRunner) { recorded.seconds.append($0) }
            runner = fakeRunner
            pauses = recorded
        }
    }

    @Test("A 502 is retried with backoff until the call succeeds")
    func retriesBadGateway() throws {
        let harness = Harness([Self.badGateway, Self.badGateway, Self.success])
        let data = try harness.host.graphQL(query: "query { viewer { login } }")
        #expect(data == Self.success.stdout)
        #expect(harness.runner.invocations.count == 3)
        #expect(harness.pauses.seconds == [2, 4])
        #expect(harness.runner.invocations[0] == ["gh", "api", "graphql", "--method", "POST", "--input", "-"])
        let body = try #require(harness.runner.inputs[0])
        let object = try JSONSerialization.jsonObject(with: body) as? [String: String]
        #expect(object?["query"] == "query { viewer { login } }")
    }

    @Test("After 5 failed tries the host gives up")
    func givesUp() {
        let harness = Harness(Array(repeating: Self.badGateway, count: 6))
        #expect(throws: CorpusError.self) { try harness.host.graphQL(query: "query { x }") }
        #expect(harness.runner.invocations.count == GitHubCLIHost.maximumAttempts)
        #expect(harness.pauses.seconds == [2, 4, 8, 16])
    }

    @Test("A secondary rate limit is retried too")
    func secondaryRateLimit() throws {
        let limited = CommandOutput(
            exitStatus: 1, stdout: Data(), stderr: "gh: You have exceeded a secondary rate limit. (HTTP 403)"
        )
        let harness = Harness([limited, Self.success])
        _ = try harness.host.raw(path: "repos/o/r/commits/main", accept: "application/vnd.github.sha")
        #expect(harness.runner.invocations.count == 2)
        let expected = ["gh", "api", "-H", "Accept: application/vnd.github.sha", "repos/o/r/commits/main"]
        #expect(harness.runner.invocations[0] == expected)
    }

    @Test("Other failures are not retried")
    func noRetry() {
        let notFound = CommandOutput(exitStatus: 1, stdout: Data(), stderr: "gh: Not Found (HTTP 404)")
        let harness = Harness([notFound, Self.success])
        #expect(throws: CorpusError.self) { try harness.host.raw(path: "repos/o/r", accept: "application/json") }
        #expect(harness.runner.invocations.count == 1)
    }

    @Test("A GraphQL body with data and errors is returned although gh exits 1")
    func partialData() throws {
        let body = Data(#"{"data":{"r0":null},"errors":[{"type":"NOT_FOUND","path":["r0"],"message":"x"}]}"#.utf8)
        let harness = Harness([CommandOutput(exitStatus: 1, stdout: body, stderr: "gh: Could not resolve")])
        #expect(try harness.host.graphQL(query: "query { r0: repository(owner: \"a\", name: \"b\") { id } }") == body)
    }

    @Test("A path that looks like an option is refused before gh runs")
    func optionLikePath() {
        let harness = Harness([Self.success])
        #expect(throws: CorpusError.self) { try harness.host.raw(path: "--hostname=evil", accept: "application/json") }
        #expect(harness.runner.invocations.isEmpty)
    }

    @Test("503, 504 and GraphQL's timeout message are transient and retried")
    func otherTransientFailures() throws {
        let unavailable = CommandOutput(exitStatus: 1, stdout: Data(), stderr: "gh: HTTP 503: Service Unavailable")
        let timeout = CommandOutput(exitStatus: 1, stdout: Data(), stderr: "gh: HTTP 504: Gateway Timeout")
        let graphQLTimeout = CommandOutput(
            exitStatus: 1,
            stdout: Data(#"{"errors":[{"message":"Something went wrong while executing your query."}]}"#.utf8),
            stderr: "gh: Something went wrong while executing your query."
        )
        for output in [unavailable, timeout, graphQLTimeout] {
            #expect(GitHubCLIHost.retryClass(of: output) == .transient)
        }
        let harness = Harness([unavailable, timeout, graphQLTimeout, Self.success])
        #expect(try harness.host.graphQL(query: "query { x }") == Self.success.stdout)
        #expect(harness.runner.invocations.count == 4)
        #expect(harness.pauses.seconds == [2, 4, 8])
    }

    @Test("A secondary rate limit waits at least a minute, doubling: 60, 120, 240, 480")
    func secondaryRateLimitDelays() {
        let limited = CommandOutput(
            exitStatus: 1, stdout: Data(), stderr: "gh: You have exceeded a secondary rate limit. (HTTP 403)"
        )
        #expect(GitHubCLIHost.retryClass(of: limited) == .rateLimit)
        let harness = Harness(Array(repeating: limited, count: 6))
        #expect(throws: CorpusError.self) { try harness.host.graphQL(query: "query { x }") }
        #expect(harness.pauses.seconds == [60, 120, 240, 480])
    }
}
