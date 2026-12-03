import Foundation

/// ``CorpusHost`` on the GitHub CLI: `/usr/bin/env gh api ...`, one request at a time (no
/// concurrency, which GitHub's secondary rate limits punish). A transient failure or a secondary rate
/// limit is retried with exponential backoff (``RetryClass``), at most ``maximumAttempts`` tries in all.
public struct GitHubCLIHost: CorpusHost {
    /// Tries per request, the first included.
    public static let maximumAttempts = 5

    private static let environment = [
        "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "GH_PAGER": "cat", "NO_COLOR": "1",
        "LC_ALL": "C",
    ]

    private let runner: any CommandRunner
    private let pause: (Int) -> Void

    /// A host running `gh` as a subprocess and sleeping between retries.
    public init() {
        self.init(runner: ProcessCommandRunner()) { seconds in
            Thread.sleep(forTimeInterval: TimeInterval(seconds))
        }
    }

    /// A host running its commands through `runner` and waiting with `pause` (seconds) between tries.
    init(runner: any CommandRunner, pause: @escaping (Int) -> Void) {
        self.runner = runner
        self.pause = pause
    }

    /// Text that marks a transient failure: HTTP 502 (GitHub's answer to a heavy GraphQL batch), 503
    /// and 504, reset connections and timeouts, and GraphQL's own timeout message.
    static let transientMarkers = [
        "http 502", "502 bad gateway", "http 503", "503 service unavailable", "http 504", "504 gateway timeout",
        "connection reset", "i/o timeout", "tls handshake timeout", "something went wrong while executing your query",
    ]

    /// The seconds to wait after failed try `attempt` (1-based): 2, 4, 8, 16 for a transient failure;
    /// 60, 120, 240, 480 for a secondary rate limit, since GitHub asks for at least a minute.
    static func delay(afterAttempt attempt: Int, for retryClass: RetryClass = .transient) -> Int {
        let step = min(attempt, 10)
        switch retryClass {
        case .transient: return 1 << step
        case .rateLimit: return 60 << (step - 1)
        }
    }

    /// Why a failed `gh api` call is worth another try, or nil when it is not.
    static func retryClass(of output: CommandOutput) -> RetryClass? {
        let text = (output.stderr + "\n" + (String(bytes: output.stdout, encoding: .utf8) ?? "")).lowercased()
        if text.contains("secondary rate limit") {
            return .rateLimit
        }
        return transientMarkers.contains(where: text.contains) ? .transient : nil
    }

    /// Whether `data` is a GraphQL response body carrying a non-null `data` member.
    static func hasData(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = object["data"] else {
            return false
        }
        return !(payload is NSNull)
    }

    /// `gh api graphql` with the query as a JSON body on standard input.
    public func graphQL(query: String) throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: ["query": query], options: [.sortedKeys])
        return try perform(["gh", "api", "graphql", "--method", "POST", "--input", "-"], input: body, graphQL: true)
    }

    /// `gh api -H 'Accept: <accept>' <path>`.
    public func raw(path: String, accept: String) throws -> Data {
        guard !path.hasPrefix("-") else {
            throw CorpusError.invalidInput("a host path may not begin with '-': \(path)")
        }
        return try perform(["gh", "api", "-H", "Accept: \(accept)", path], input: nil, graphQL: false)
    }

    private func perform(_ arguments: [String], input: Data?, graphQL: Bool) throws -> Data {
        var attempt = 1
        while true {
            let output = try runner.run(arguments, standardInput: input, environment: Self.environment)
            if output.exitStatus == 0 {
                return output.stdout
            }
            if let retryClass = Self.retryClass(of: output) {
                guard attempt < Self.maximumAttempts else {
                    throw CorpusError.host("gh api still failing after \(attempt) tries: \(Self.firstLine(output))")
                }
                pause(Self.delay(afterAttempt: attempt, for: retryClass))
                attempt += 1
                continue
            }
            // `gh api graphql` exits 1 when the body has `errors`, even beside `data`; the caller
            // reads the errors (a not-found alias is data, not a failure).
            if graphQL, Self.hasData(output.stdout) {
                return output.stdout
            }
            throw CorpusError.host("gh api exited \(output.exitStatus): \(Self.firstLine(output))")
        }
    }

    private static func firstLine(_ output: CommandOutput) -> String {
        let text = output.stderr.isEmpty ? String(bytes: output.stdout, encoding: .utf8) ?? "" : output.stderr
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.isEmpty ? "no message" : line
    }
}
