import Foundation

/// SW-11: reads a `swift build` log written to a file (verified on Swift 6.4, both build systems).
///
/// Lines that start with whitespace or `|` echo code snippets and are skipped, except an
/// `` `- path:l:c: note: expanded code originates here `` line, which locates the macro error
/// before it. Job and summary lines (`… failed with a nonzero exit code`, `emit-module command
/// failed`, `link command failed`, `Build failed`) are not errors of their own.
enum SwiftBuildLogParser {
    static let noise = [
        "failed with a nonzero exit code", "emit-module command failed", "link command failed",
    ]
    static let summary = "Build failed"

    static func read(_ log: String, paths: PackagePaths) -> BuildLogReading {
        let located = /^(\/.+?):(\d+):(\d+): error: (.*)$/
        let macro = /^macro expansion ([#@][^:]+):(\d+):(\d+): error: (.*)$/
        let origin = /^\s*(?:\|\s*)*`- (\/.+?):(\d+):(\d+): note: expanded code originates here\s*$/
        let bare = /^error: (.*)$/
        let lines = BuildDiagnostics.plain(log)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        var reading = BuildLogReading()
        var seen: Set<BuildError> = []
        for (index, line) in lines.enumerated() {
            guard let first = line.first, !first.isWhitespace, first != "|" else {
                continue
            }
            if isLinkError(line) {
                reading.hasLinkError = true
                continue
            }
            if let match = line.wholeMatch(of: located) {
                let error = buildError(String(match.1), String(match.2), String(match.3), String(match.4), paths)
                append(error, to: &reading, seen: &seen)
            } else if let match = line.wholeMatch(of: macro) {
                let following = lines[(index + 1)..<min(lines.count, index + 4)]
                let note = following.lazy.compactMap { $0.wholeMatch(of: origin) }.first
                guard let note else {
                    reading.unlocated.append("macro expansion \(match.1): \(match.4)")
                    continue
                }
                let error = buildError(String(note.1), String(note.2), String(note.3), String(match.4), paths)
                append(error, to: &reading, seen: &seen)
            } else if let match = line.wholeMatch(of: bare) {
                let message = String(match.1)
                guard message != summary, !noise.contains(where: message.contains) else {
                    continue
                }
                let cause = manifestCause(message, after: lines[(index + 1)...])
                reading.unlocated.append(paths.scrub(withoutCompileCommand(message) + cause))
            } else if line.contains(": error: "), !noise.contains(where: line.contains) {
                // `<root>/Package.swift: Target-product: clang: error: …` and other prefixed errors.
                reading.unlocated.append(paths.scrub(line))
            }
        }
        return reading
    }

    /// NFR-1, E89: SwiftPM's `'<package>': Invalid manifest (compiled with: [...])` names the
    /// manifest compiler's whole command line, with a fresh temporary directory per run; the
    /// command is left out, and the manifest's own located errors carry the evidence.
    static func withoutCompileCommand(_ message: String) -> String {
        guard let range = message.firstRange(of: /\s*\(compiled with: \[.*\]\)\s*$/) else {
            return message
        }
        return String(message[..<range.lowerBound])
    }

    /// What Swift prints when a program stops itself with `fatalError`, `precondition`, `assert` or an
    /// error it throws at top level (`Swift/ErrorType.swift:254: Fatal error: Error raised at top level: …`).
    private static var manifestStop: Regex<(Substring, Substring)> {
        /[\w@.+\-]+\.swift:\d+: ((?:Fatal error|Precondition failed|Assertion failed)(?:: .*)?)$/
    }

    /// E116: a manifest that stops itself (`main/Package.swift:3: Fatal error: Please set JDK_ROOT`) says why
    /// after `Invalid manifest`, often naming the variable it needs. The compiler's warnings may stand
    /// between, and the message may follow the last of them on one line.
    private static func manifestCause(_ message: String, after lines: some Sequence<String>) -> String {
        guard message.contains("Invalid manifest") else {
            return ""
        }
        for line in lines.prefix(while: { !$0.hasPrefix("error: ") }) {
            if let match = line.firstMatch(of: manifestStop) {
                return ": \(match.1)"
            }
        }
        return ""
    }

    private static func append(_ error: BuildError, to reading: inout BuildLogReading, seen: inout Set<BuildError>) {
        if seen.insert(error).inserted {
            reading.errors.append(error)
        }
    }

    /// Linker failures: `Undefined symbols for architecture`, an `ld:` line other than a
    /// warning, `linker command failed`, `duplicate symbol`.
    static func isLinkError(_ line: String) -> Bool {
        line.hasPrefix("Undefined symbols for architecture")
            || (line.hasPrefix("ld: ") && !line.hasPrefix("ld: warning:"))
            || line.contains("linker command failed")
            || line.hasPrefix("duplicate symbol")
    }

    private static func buildError(
        _ path: String, _ line: String, _ column: String, _ text: String, _ paths: PackagePaths
    ) -> BuildError {
        let relative = paths.relative(path) ?? path
        var message = text
        var tag: String?
        if let match = text.wholeMatch(of: /^(.*?)\s*\[#(\w+)\]$/) {
            message = String(match.1)
            tag = String(match.2)
        }
        return BuildError(
            path: relative, line: Int(line) ?? 0, column: Int(column) ?? 0, message: paths.scrub(message),
            group: tag, isInPackage: relative != path
        )
    }
}
