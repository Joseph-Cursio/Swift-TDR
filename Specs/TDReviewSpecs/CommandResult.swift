import Foundation

/// What a `td-review` command left when it had ended: everything a scenario's Then steps ask about.
struct CommandResult {
    /// The exit code, or 128 and the signal's number when a signal ended it, as a shell gives it.
    var status: Int
    var output: String
    var errors: String
    /// The files of the repository, `.git` included, that aren't as they were.
    var changedFiles: [String]
    /// How many of the processes it started, or they did, were still running.
    var stillRunning: Int
    /// Whether it started a build or the tests. Otherwise there is nothing it could have left.
    var hasStarted: Bool
    /// The run folders below `td-review-arms` in the temporary directory.
    var runFolders: [String]
    /// The lock files that its builds left, as SwiftPM does.
    var locks: [String]
    /// The names of the variables that each build and each run of the tests had.
    var variables: [StandInSwift.Stage: [Set<String>]]
}
