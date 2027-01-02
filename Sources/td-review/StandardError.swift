import Foundation

/// What `td-review` writes to standard error: warnings, errors and, with `td-review pr`, which step it is at (E156).
enum StandardError {
    /// Writes `line`, or nothing if the terminal is closed or nobody reads any more, as in `2>&1 | head`. SIGPIPE
    /// would end a run there and leave its files. It is ignored only meanwhile, since a command that is started
    /// inherits that.
    static func write(_ line: String) {
        let previous = signal(SIGPIPE, SIG_IGN)
        try? FileHandle.standardError.write(contentsOf: Data((line + "\n").utf8))
        signal(SIGPIPE, previous)
    }
}
