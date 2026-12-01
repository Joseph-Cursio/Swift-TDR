/// How one `swift build` ended, with its log.
struct BuildResult: Hashable, Sendable {
    var succeeded: Bool
    var timedOut: Bool
    var log: String
}
