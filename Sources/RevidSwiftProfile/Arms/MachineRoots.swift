import Foundation

/// NFR-1, E93, E114: the directories whose paths differ from one machine or account to another, in every
/// spelling the tools print, and their scrub to a placeholder.
/// - The temporary-directory root (`$TMPDIR`, `NSTemporaryDirectory()`: `/var/folders/<xx>/<id>/T` on
///   macOS, `/tmp` on Linux) reads `<tmp>`. SwiftPM puts its own temporary directories there (a manifest's
///   `-vfsoverlay` and `-o` paths), and on macOS Foundation's temporary directory is shared with the tests (E15).
/// - The home directory (`$HOME`, and the account's own) reads `<home>`. It names the user, and an Xcode, a
///   toolchain or SwiftPM's caches can be under it (E114).
struct MachineRoots: Sendable {
    /// One spelling of a root and what replaces it.
    struct Root: Hashable {
        var spelling: String
        var placeholder: String
    }

    static let temporaryPlaceholder = "<tmp>"
    static let homePlaceholder = "<home>"

    /// The process's roots, read once. The account's home comes from the password database too, since
    /// `HOME` may be set to another directory.
    static let process = Self(
        temporary: [ProcessInfo.processInfo.environment["TMPDIR"], NSTemporaryDirectory()].compactMap(\.self),
        home: [ProcessInfo.processInfo.environment["HOME"], accountHome()].compactMap(\.self)
    )

    /// Each spelling without its trailing slash, longest first, so `/private/var/…/T` is replaced before
    /// `/var/…/T` could match inside it, and a root inside the other one before that one.
    let roots: [Root]

    /// The roots' directories, each with and without macOS's `/private` and resolved through its symbolic
    /// links (`/tmp` → `/private/tmp`). A path that is not absolute, or `/`, is no root: scrubbing it would
    /// rewrite ordinary words or every absolute path. A directory that is both reads `<tmp>`.
    init(temporary: [String] = [], home: [String] = []) {
        let temporarySpellings = Self.spellings(of: temporary)
        let homeSpellings = Self.spellings(of: home).subtracting(temporarySpellings)
        roots = (temporarySpellings.map { Root(spelling: $0, placeholder: Self.temporaryPlaceholder) }
            + homeSpellings.map { Root(spelling: $0, placeholder: Self.homePlaceholder) })
            .sorted { lhs, rhs in
                lhs.spelling.count != rhs.spelling.count
                    ? lhs.spelling.count > rhs.spelling.count : lhs.spelling < rhs.spelling
            }
    }

    private static func spellings(of paths: [String]) -> Set<String> {
        var found = Set<String>()
        for path in paths.map(trimmed) where path.hasPrefix("/") && path != "/" {
            for spelling in [path, resolved(path)].compactMap(\.self).map(trimmed) {
                found.insert(spelling)
                found.insert(otherSpelling(of: spelling))
            }
        }
        return found.filter { !$0.isEmpty && $0 != "/" }
    }

    /// `text` with each occurrence of a root replaced by its placeholder where it is a whole path
    /// prefix: it starts a path (``startsPath(_:)``: so `/Users/me/tmp/x` keeps its spelling when the
    /// root is `/tmp`, and `file:///var/…/T/x` and `-L/tmp/x` do not), and it ends the path or a `/`
    /// follows (so `/tmpfiles` and `/var/…/Tests` keep theirs). A sentence's period after it ends it.
    func scrub(_ text: String) -> String {
        roots.reduce(text) { Self.replacing($1, in: $0) }
    }

    private static func replacing(_ root: Root, in text: String) -> String {
        guard text.contains(root.spelling) else {
            return text
        }
        var result = ""
        var rest = text[...]
        while let range = rest.range(of: root.spelling) {
            let before = text[..<range.lowerBound], after = text[range.upperBound...]
            result += rest[..<range.lowerBound]
            if startsPath(before), endsPath(after), !Self.isClosingTag(root, before, after) {
                result += root.placeholder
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

    /// Whether the root is an XML closing tag, `</root>`, which the home directory `/root` would otherwise
    /// match. An element's name holds no `/`, so Foundation's `NSBundle </Users/me> (loaded)` is a path.
    private static func isClosingTag(_ root: Root, _ before: Substring, _ after: Substring) -> Bool {
        before.last == "<" && after.first == ">" && !root.spelling.dropFirst().contains("/")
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

    /// The account's home directory in the password database.
    private static func accountHome() -> String? {
        getpwuid(getuid()).flatMap { entry in entry.pointee.pw_dir.map { String(cString: $0) } }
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
