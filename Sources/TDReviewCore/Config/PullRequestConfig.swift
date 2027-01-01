import Foundation

/// E128: the limits on a pull request's own `.td-review.yml`. Nobody has reviewed it yet, and TD-Review reads it only
/// to say what it does to the known-flaky list, so a file that could take the YAML parser minutes is left unread.
///
/// Yams hashes each key with all that is inside it, once per level of nesting, so the time grows with the size times
/// the depth, and with what an alias stands for. The checks read bytes, not YAML: each counts at least what the parser
/// would find, so nothing hides behind a comment or a quote, but a file may be left unread for what only looks like it.
enum PullRequestConfig {
    static let maxBytes = 65_536
    /// A key that isn't a plain text needs one of these for each level.
    static let maxOpeners = 100
    /// How often the file is parsed again to find the line of a repeated key (``RepeatedKey``).
    static let repeatSearches = 5

    /// Why `data` isn't parsed; `nil` when it can be.
    static func refusal(_ data: Data) -> String? {
        guard data.count <= maxBytes else {
            return "is larger than \(maxBytes / 1_024) KiB"
        }
        let bytes = [UInt8](data)
        if bytes.indices.contains(where: { mayStartAnchor(bytes, at: $0) }) {
            return "may use a YAML anchor (`&name`)"
        }
        guard bytes.indices.count(where: { mayOpenKey(bytes, at: $0) }) <= maxOpeners else {
            return "has more than \(maxOpeners) of `[`, `{` and `? `"
        }
        return nil
    }

    /// `&name`, but not the `&` of `R&D`. Without an anchor an alias is an error, however many there are.
    private static func mayStartAnchor(_ bytes: [UInt8], at index: Int) -> Bool {
        guard bytes[index] == UInt8(ascii: "&"), index + 1 < bytes.count else {
            return false
        }
        let next = bytes[index + 1]
        let isName = isLetterOrDigit(next) || next == UInt8(ascii: "_") || next == UInt8(ascii: "-")
        return isName && (index == 0 || !isLetterOrDigit(bytes[index - 1]))
    }

    /// `[`, `{`, or a `?` with no visible ASCII character after it.
    private static func mayOpenKey(_ bytes: [UInt8], at index: Int) -> Bool {
        switch bytes[index] {
        case UInt8(ascii: "["), UInt8(ascii: "{"):
            true

        case UInt8(ascii: "?"):
            index + 1 == bytes.count || !(0x21...0x7E).contains(bytes[index + 1])

        default:
            false
        }
    }

    private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
        (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
    }
}
