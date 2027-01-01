import Yams

/// The first key a `.td-review.yml` sets again, with the line of the repeat (E57).
///
/// Yams refuses a mapping with a repeated key before it builds it, and marks the key's first use. So each
/// use it marks is renamed in a copy of the text, which moves no line, until the copy parses. The copy's
/// tree then has every use, and the line of each.
struct RepeatedKey: Hashable {
    /// The uses one search renames at most: far more than a real file repeats, and the search always ends.
    static let renameLimit = 100

    let name: String
    let line: Int

    /// `nil` when the repeat can't be told: the key is written with escapes, an anchor or a tag, the mapping is
    /// neither the file's nor a key's value (which no key of CF-1 takes), or the text has another error or too many
    /// repeats.
    static func find(in text: String, searches: Int = renameLimit) -> Self? {
        var scalars = Array(text.unicodeScalars)
        var originals: [String: String] = [:]
        for _ in 0..<searches {
            var copy = String.UnicodeScalarView()
            copy.append(contentsOf: scalars)
            do {
                return try Yams.compose(yaml: String(copy)).flatMap { first(in: $0, originals: originals) }
            } catch let YamlError.duplicatedKeysInMapping(names, context) {
                guard let used = names.first, let start = nameStart(used, at: context.mark, in: scalars) else {
                    return nil
                }
                let prefix = "td-review-use-\(originals.count)-"
                originals[prefix + used] = used
                scalars.insert(contentsOf: prefix.unicodeScalars, at: start)
            } catch {
                return nil
            }
        }
        return nil
    }

    /// Where `name` starts in the key at `mark`, after its quote if it has one; `nil` if it is not there as written.
    private static func nameStart(_ name: String, at mark: Mark, in scalars: [Unicode.Scalar]) -> Int? {
        var start = 0
        for _ in 1..<max(mark.line, 1) {
            guard let lineEnd = scalars[start...].firstIndex(of: "\n") else {
                return nil
            }
            start = lineEnd + 1
        }
        start += mark.column - 1
        if scalars.indices.contains(start), ["\"", "'"].contains(scalars[start]) {
            start += 1
        }
        guard start >= 0, start <= scalars.count, scalars[start...].starts(with: name.unicodeScalars) else {
            return nil
        }
        return start
    }

    /// The first repeat in the file's mapping or in a key's value, by line.
    private static func first(in root: Node, originals: [String: String]) -> Self? {
        guard case .mapping(let file) = root else {
            return nil
        }
        let nested = file.compactMap { pair -> Node.Mapping? in
            guard case .mapping(let mapping) = pair.value else {
                return nil
            }
            return mapping
        }
        return ([file] + nested).compactMap { first(in: $0, originals: originals) }.min { $0.line < $1.line }
    }

    private static func first(in mapping: Node.Mapping, originals: [String: String]) -> Self? {
        var seen: Set<String> = []
        for (key, _) in mapping {
            guard let written = key.string, let mark = key.mark else {
                continue
            }
            let original = originals[written] ?? written
            guard seen.insert(original).inserted else {
                return Self(name: original, line: mark.line)
            }
        }
        return nil
    }
}
