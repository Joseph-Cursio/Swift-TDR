import Foundation
import Yams

/// Typed reads of `.td-review.yml` nodes, each failing with the node's line.
struct ConfigReader {
    let origin: String

    func error(_ node: Node, _ message: String) -> ConfigError {
        ConfigError(origin: origin, message: message, line: node.mark.map(\.line))
    }

    func scalar(_ node: Node, what: String) throws -> Node.Scalar {
        switch node {
        case .scalar(let scalar):
            return scalar

        case .alias:
            throw error(node, "YAML aliases are not supported")

        case .mapping, .sequence:
            throw error(node, "expected \(what), found a \(node.isMapping ? "mapping" : "list")")
        }
    }

    func string(_ node: Node, what: String) throws -> String {
        let text = try scalar(node, what: what).string
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw error(node, "expected \(what), found an empty value")
        }
        return text
    }

    /// A list of non-empty strings, in file order.
    func strings(_ node: Node, key: String) throws -> [String] {
        guard case .sequence(let sequence) = node else {
            throw error(node, "`\(key)` must be a list")
        }
        return try sequence.map { try string($0, what: "a string in `\(key)`") }
    }

    func integer(_ node: Node, key: String, in range: ClosedRange<Int>) throws -> Int {
        let text = try scalar(node, what: "a whole number for `\(key)`").string
        guard let value = Int(text), range.contains(value) else {
            throw error(node, "`\(key)` must be a whole number from \(range.lowerBound) to \(range.upperBound)")
        }
        return value
    }

    func seconds(_ node: Node, key: String) throws -> Double {
        let text = try scalar(node, what: "a number of seconds for `\(key)`").string
        guard let value = Double(text), value.isFinite, value > 0 else {
            throw error(node, "`\(key)` must be a positive number of seconds")
        }
        return value
    }

    /// `NAME: value` pairs, and the line of each name; names are shell variable names.
    func variables(_ node: Node, key: String) throws -> (values: [String: String], lines: [String: Int]) {
        guard case .mapping(let mapping) = node else {
            throw error(node, "`\(key)` must be a mapping of variable names to values")
        }
        var variables: [String: String] = [:]
        var lines: [String: Int] = [:]
        for (nameNode, valueNode) in mapping {
            let name = try string(nameNode, what: "a variable name")
            guard Self.isVariableName(name) else {
                throw error(nameNode, "`\(name)` is not a variable name (letters, digits and `_`, not first a digit)")
            }
            guard variables[name] == nil else {
                throw error(nameNode, "`\(name)` is pinned twice")
            }
            variables[name] = try scalar(valueNode, what: "a value for `\(name)`").string
            lines[name] = nameNode.mark?.line
        }
        return (variables, lines)
    }

    static func isVariableName(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, first == "_" || CharacterSet.letters.contains(first),
              first.isASCII else {
            return false
        }
        return name.unicodeScalars.allSatisfy { $0.isASCII && ($0 == "_" || CharacterSet.alphanumerics.contains($0)) }
    }
}

private extension Node {
    var isMapping: Bool {
        if case .mapping = self { return true }
        return false
    }
}
