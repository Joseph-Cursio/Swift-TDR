/// EX-10: a tag SwiftPM reads as a version: `1.2.3` or `v1.2.3`, with an optional pre-release
/// and build metadata. Pre-releases order below their release; build metadata is ignored.
struct SemanticVersion: Hashable, Sendable, Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int
    /// Dot-separated identifiers after `-`; empty for a release.
    let prerelease: [String]

    /// The version a tag names, or `nil` when the tag is not a version.
    init?(tag: String) {
        var text = Substring(tag)
        if text.first == "v" {
            text = text.dropFirst()
        }
        if let plus = text.firstIndex(of: "+") {
            text = text[..<plus]
        }
        var identifiers: [String] = []
        if let dash = text.firstIndex(of: "-") {
            identifiers = text[text.index(after: dash)...].split(separator: ".", omittingEmptySubsequences: false)
                .map(String.init)
            text = text[..<dash]
            guard !identifiers.isEmpty, identifiers.allSatisfy({ !$0.isEmpty }) else {
                return nil
            }
        }
        let numbers = text.split(separator: ".", omittingEmptySubsequences: false)
        guard numbers.count == 3,
              numbers.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let first = Int(numbers[0]), let second = Int(numbers[1]), let third = Int(numbers[2])
        else {
            return nil
        }
        major = first
        minor = second
        patch = third
        prerelease = identifiers
    }

    var isPrerelease: Bool { !prerelease.isEmpty }

    var description: String {
        "\(major).\(minor).\(patch)" + (prerelease.isEmpty ? "" : "-" + prerelease.joined(separator: "."))
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        let left = [lhs.major, lhs.minor, lhs.patch]
        let right = [rhs.major, rhs.minor, rhs.patch]
        if left != right {
            return left.lexicographicallyPrecedes(right)
        }
        switch (lhs.prerelease.isEmpty, rhs.prerelease.isEmpty) {
        case (true, _):
            return false

        case (false, true):
            return true

        case (false, false):
            return lhs.prerelease.lexicographicallyPrecedes(rhs.prerelease, by: identifierPrecedes)
        }
    }

    /// SemVer §11: numeric identifiers compare numerically and below alphanumeric ones.
    private static func identifierPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        switch (Int(lhs), Int(rhs)) {
        case let (left?, right?):
            return left < right

        case (.some, nil):
            return true

        case (nil, .some):
            return false

        case (nil, nil):
            return lhs < rhs
        }
    }
}
