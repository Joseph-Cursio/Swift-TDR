import Foundation
import Yams

public extension TDReviewConfig {
    /// CF-1: reads a `.td-review.yml`. An empty file sets nothing. Unknown keys, wrong types, values
    /// out of range and repeated keys are errors that name the line; a YAML alias reads as what it
    /// names (E57).
    ///
    /// - Parameter origin: How errors and the header name the file.
    /// - Throws: ``ConfigError``.
    static func parse(_ text: String, origin: String) throws -> Self {
        try parse(text, origin: origin, repeatSearches: RepeatedKey.renameLimit)
    }

    /// `repeatSearches`: how often the text is parsed again to find the line of a repeated key. If that isn't enough,
    /// the error names the line of the key's first use.
    internal static func parse(_ text: String, origin: String, repeatSearches: Int) throws -> Self {
        let root: Node?
        do {
            root = try Yams.compose(yaml: text)
        } catch let YamlError.duplicatedKeysInMapping(duplicates, context) {
            // Yams marks the key's first use; the mistake is the repeat.
            let repeated = RepeatedKey.find(in: text, searches: repeatSearches)
            let keys = repeated.map { [$0.name] } ?? duplicates
            throw ConfigError(
                origin: origin,
                message: "\(keys.map { "`\($0)`" }.joined(separator: ", ")) is set twice",
                line: repeated?.line ?? context.mark.line
            )
        } catch {
            throw ConfigError(origin: origin, message: "not valid YAML: \(error)")
        }
        // No document, or one with no value (`---` alone, `~`): nothing is set.
        guard let root, root.null == nil else {
            return Self()
        }
        let reader = ConfigReader(origin: origin)
        guard case .mapping(let mapping) = root else {
            throw reader.error(root, "the file must be a mapping of keys to values")
        }
        var config = Self()
        var seen: Set<String> = []
        for (keyNode, value) in mapping {
            let key = try reader.string(keyNode, what: "a key")
            guard seen.insert(key).inserted else {
                throw reader.error(keyNode, "`\(key)` is set twice")
            }
            try config.set(key, to: value, keyNode: keyNode, reader: reader)
        }
        return config
    }

    private mutating func set(_ key: String, to value: Node, keyNode: Node, reader: ConfigReader) throws {
        switch key {
        case "test_support":
            testSupport = try reader.strings(value, key: key)

        case "snapshots":
            snapshots = try reader.strings(value, key: key).map(GlobPattern.init)

        case "known_flaky":
            knownFlaky = try reader.strings(value, key: key)

        case "tier":
            tier = try reader.integer(value, key: key, in: 0...2)

        case "repeat":
            repetitions = try reader.integer(value, key: key, in: 1...100)

        case "watchdog":
            watchdog = try reader.seconds(value, key: key)

        case "pinned":
            (pinned, pinnedLines) = try reader.variables(value, key: key)

        default:
            let known = Self.keys.map { "`\($0)`" }.joined(separator: ", ")
            throw reader.error(keyNode, "unknown key `\(key)`; the keys are \(known) (CF-1)")
        }
    }
}
