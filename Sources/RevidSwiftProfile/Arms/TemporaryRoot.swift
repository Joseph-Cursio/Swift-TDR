import Foundation

/// NFR-1, E93: the machine's temporary-directory root (`$TMPDIR`, `NSTemporaryDirectory()`:
/// `/var/folders/<xx>/<id>/T` on macOS, `/tmp` on Linux) in every spelling the tools print, and
/// its scrub to ``placeholder``. SwiftPM puts its own temporary directories there (a manifest's
/// `-vfsoverlay` and `-o` paths), and on macOS Foundation's temporary directory is shared with
/// the tests (E15), so a log or message naming it would differ from one machine to another.
struct TemporaryRoot: Sendable {
    static let placeholder = "<tmp>"

    /// The process's root, read once: `TMPDIR` and `NSTemporaryDirectory()`.
    static let process = Self(paths: [
        ProcessInfo.processInfo.environment["TMPDIR"], NSTemporaryDirectory(),
    ].compactMap(\.self))

    /// Each spelling without its trailing slash, longest first, so `/private/var/…/T` is
    /// replaced before `/var/…/T` could match inside it.
    let spellings: [String]

    /// The roots in `paths`, each with and without macOS's `/private` and resolved through its
    /// symbolic links (`/tmp` → `/private/tmp`). An empty path or `/` is no root: scrubbing it
    /// would rewrite every absolute path.
    init(paths: [String]) {
        var found = Set<String>()
        for path in paths {
            let trimmed = Self.trimmed(path)
            guard !trimmed.isEmpty, trimmed != "/" else {
                continue
            }
            for spelling in [trimmed, Self.resolved(trimmed)].compactMap(\.self).map(Self.trimmed) {
                found.insert(spelling)
                found.insert(Self.otherSpelling(of: spelling))
            }
        }
        spellings = found.filter { !$0.isEmpty && $0 != "/" }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
    }

    /// `text` with each occurrence of the root replaced by ``placeholder`` where it is a whole path
    /// prefix: it starts a path (``startsPath(_:)``: so `/Users/me/tmp/x` keeps its spelling when the
    /// root is `/tmp`, and `file:///var/…/T/x` and `-L/tmp/x` do not), and it ends the path or a `/`
    /// follows (so `/tmpfiles` and `/var/…/Tests` keep theirs). A sentence's period after it ends it.
    func scrub(_ text: String) -> String {
        spellings.reduce(text) { Self.replacingRoot($1, in: $0) }
    }

    private static func replacingRoot(_ root: String, in text: String) -> String {
        guard text.contains(root) else {
            return text
        }
        var result = ""
        var rest = text[...]
        while let range = rest.range(of: root) {
            let ends = endsPath(text[range.upperBound...])
            result += rest[..<range.lowerBound]
            if startsPath(text[..<range.lowerBound]), ends {
                result += placeholder
            } else {
                result += rest[range]
            }
            rest = rest[range.upperBound...]
        }
        return result + rest
    }

    /// Whether an absolute path starts where `before` ends: at the start of the text, after a
    /// character no path holds (a space, a quote, `=`, `:`, `(`), after a file URL's scheme
    /// (`file://`, as Foundation prints a URL: `NSURL=file:///var/…/T/x`), or after a response
    /// file's `@` or a one-letter option glued to its value (`-L`, `-I`, `-F`, `-o`) that itself
    /// stands after such a character, as a compiler or linker prints them (`'-L/var/…/T/x'`).
    private static func startsPath(_ before: Substring) -> Bool {
        guard let last = before.last, isPathCharacter(last) else {
            return true
        }
        if before.hasSuffix("file://") {
            return true
        }
        if last == "@" {
            return standsAlone(before.dropLast())
        }
        if last.isASCII, last.isLetter, before.dropLast().last == "-" {
            return standsAlone(before.dropLast(2))
        }
        return false
    }

    /// Whether `before` ends where a word may start: at the start or after a non-path character.
    private static func standsAlone(_ before: Substring) -> Bool {
        before.last.map { !isPathCharacter($0) } ?? true
    }

    /// Whether the root ends a path component where `after` begins.
    private static func endsPath(_ after: Substring) -> Bool {
        guard let next = after.first else {
            return true
        }
        if next == "/" {
            return true
        }
        if next == "." {
            return after.dropFirst().first.map { !isNameCharacter($0) && $0 != "." } ?? true
        }
        return !isNameCharacter(next)
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || "_-~+@".contains(character)
    }

    /// A `>` counts, so a path after a placeholder (`<run>/tmp/x`) keeps its spelling; a `/` counts,
    /// so a root inside another path does too, except after `file://` (``startsPath(_:)``).
    private static func isPathCharacter(_ character: Character) -> Bool {
        isNameCharacter(character) || "/.>".contains(character)
    }

    /// macOS reports `/tmp` and `/var` under `/private`: the spelling with it toggled.
    private static func otherSpelling(of path: String) -> String {
        path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : "/private" + path
    }

    private static func trimmed(_ path: String) -> String {
        var trimmed = path
        while trimmed.count > 1, trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    /// `path` with its symbolic links resolved, or `nil` when it does not exist.
    private static func resolved(_ path: String) -> String? {
        guard let pointer = realpath(path, nil) else {
            return nil
        }
        defer { free(pointer) }
        return String(cString: pointer)
    }
}
