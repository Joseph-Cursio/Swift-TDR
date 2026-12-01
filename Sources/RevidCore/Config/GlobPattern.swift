/// CF-1's snapshot globs (E59): a pattern over a whole package-relative path. `**` as a
/// component matches zero or more components; `*` matches any run of characters inside one
/// component; `?` matches one character. Everything else matches itself.
public struct GlobPattern: Hashable, Sendable, CustomStringConvertible {
    /// The pattern as written.
    public let text: String
    private let components: [String]

    /// A pattern; a leading `./` and empty components are ignored.
    public init(_ text: String) {
        self.text = text
        let parts = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        components = Array(parts.drop { $0 == "." })
    }

    public var description: String { text }

    /// Whether `path` (package-relative) matches the whole pattern.
    public func matches(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init).drop { $0 == "." }
        return Self.match(components[...], Array(parts)[...])
    }

    private static func match(_ pattern: ArraySlice<String>, _ path: ArraySlice<String>) -> Bool {
        guard let first = pattern.first else {
            return path.isEmpty
        }
        if first == "**" {
            // Zero components, or one more component under the same `**`.
            return match(pattern.dropFirst(), path) || (!path.isEmpty && match(pattern, path.dropFirst()))
        }
        guard let component = path.first, matchComponent(Array(first)[...], Array(component)[...]) else {
            return false
        }
        return match(pattern.dropFirst(), path.dropFirst())
    }

    private static func matchComponent(_ pattern: ArraySlice<Character>, _ text: ArraySlice<Character>) -> Bool {
        guard let first = pattern.first else {
            return text.isEmpty
        }
        switch first {
        case "*":
            return matchComponent(pattern.dropFirst(), text)
                || (!text.isEmpty && matchComponent(pattern, text.dropFirst()))

        case "?":
            return !text.isEmpty && matchComponent(pattern.dropFirst(), text.dropFirst())

        default:
            return text.first == first && matchComponent(pattern.dropFirst(), text.dropFirst())
        }
    }
}
