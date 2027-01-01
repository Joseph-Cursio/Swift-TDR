import Foundation
@testable import TDReviewCore

/// A JSON Schema validator for exactly the subset RP-5's schema uses (E54): `type`, `properties`,
/// `required`, `additionalProperties`, `items`, `enum`, `minimum`, `$ref` to `#/$defs/…`, and the
/// annotations `$schema`, `$id`, `title`, `description`, `$defs`. Any other keyword is an error,
/// so the validator never passes a document by ignoring a constraint.
struct SchemaValidator {
    static let keywords: Set<String> = [
        "$schema", "$id", "title", "description", "$defs", "$ref", "type", "properties", "required",
        "additionalProperties", "items", "enum", "minimum",
    ]

    let root: [String: JSONNode]

    init(schema: Data) throws {
        guard let members = try JSONDecoder().decode(JSONNode.self, from: schema).object else {
            throw ValidatorError("the schema is not an object")
        }
        root = members
    }

    /// The validator for the schema the code generates.
    static func standard() throws -> Self {
        try Self(schema: try PRReportSchema.json())
    }

    var definitions: [String: JSONNode] {
        root["$defs"]?.object ?? [:]
    }

    /// Every violation in `document`, as `<path>: <problem>`.
    func errors(in document: Data) throws -> [String] {
        let value = try JSONDecoder().decode(JSONNode.self, from: document)
        var errors: [String] = []
        validate(value, against: root, at: "$", into: &errors)
        return errors
    }

    // MARK: - Documents

    private func validate(
        _ value: JSONNode, against schema: [String: JSONNode], at path: String, into errors: inout [String]
    ) {
        for key in schema.keys.sorted() where !Self.keywords.contains(key) {
            errors.append("\(path): schema uses unsupported keyword \(key)")
        }
        if let ref = schema["$ref"]?.string {
            guard let target = definitions[Self.definitionName(ref)]?.object else {
                errors.append("\(path): dangling $ref \(ref)")
                return
            }
            validate(value, against: target, at: path, into: &errors)
            return
        }
        guard checkType(value, schema, path, &errors) else {
            return
        }
        checkScalar(value, schema, path, &errors)
        switch value {
        case .object(let members):
            checkObject(members, schema, path, &errors)

        case .array(let elements):
            if let items = schema["items"]?.object {
                for (index, element) in elements.enumerated() {
                    validate(element, against: items, at: "\(path)[\(index)]", into: &errors)
                }
            }

        default:
            break
        }
    }

    private func checkType(
        _ value: JSONNode, _ schema: [String: JSONNode], _ path: String, _ errors: inout [String]
    ) -> Bool {
        guard let type = schema["type"] else {
            return true
        }
        let allowed = type.strings ?? [type.string ?? ""]
        guard value.types.isDisjoint(with: allowed) else {
            return true
        }
        errors.append("\(path): expected \(allowed.joined(separator: " or ")), got \(value.summary)")
        return false
    }

    private func checkScalar(
        _ value: JSONNode, _ schema: [String: JSONNode], _ path: String, _ errors: inout [String]
    ) {
        if case .array(let options) = schema["enum"], !options.contains(value) {
            errors.append("\(path): \(value.summary) is not one of the allowed values")
        }
        if case .integer(let minimum) = schema["minimum"], case .integer(let number) = value, number < minimum {
            errors.append("\(path): \(number) is below \(minimum)")
        }
    }

    private func checkObject(
        _ members: [String: JSONNode], _ schema: [String: JSONNode], _ path: String, _ errors: inout [String]
    ) {
        let properties = schema["properties"]?.object ?? [:]
        for name in schema["required"]?.strings ?? [] where members[name] == nil {
            errors.append("\(path): missing required \(name)")
        }
        for name in members.keys.sorted() {
            if let child = properties[name]?.object, let member = members[name] {
                validate(member, against: child, at: "\(path).\(name)", into: &errors)
            } else if schema["additionalProperties"] == .bool(false) {
                errors.append("\(path): unexpected property \(name)")
            }
        }
    }

    private static func definitionName(_ ref: String) -> String {
        String(ref.dropFirst("#/$defs/".count))
    }

    // MARK: - The schema itself

    /// Problems in the schema itself: unknown keywords, dangling references, open objects,
    /// required names that are not properties, and definitions nothing references.
    func schemaProblems() -> [String] {
        var problems: [String] = []
        var referenced: Set<String> = []
        inspect(root, at: "#", problems: &problems, referenced: &referenced)
        for (name, definition) in definitions {
            if let members = definition.object {
                inspect(members, at: "#/$defs/\(name)", problems: &problems, referenced: &referenced)
            }
        }
        problems += Set(definitions.keys).subtracting(referenced).sorted().map { "#/$defs/\($0): never referenced" }
        return problems
    }

    private func inspect(
        _ schema: [String: JSONNode], at path: String, problems: inout [String], referenced: inout Set<String>
    ) {
        for key in schema.keys.sorted() where !Self.keywords.contains(key) {
            problems.append("\(path): unsupported keyword \(key)")
        }
        if let ref = schema["$ref"]?.string {
            referenced.insert(Self.definitionName(ref))
            if !ref.hasPrefix("#/$defs/") || definitions[Self.definitionName(ref)] == nil {
                problems.append("\(path): dangling $ref \(ref)")
            }
        }
        if schema["type"]?.string == "object" {
            let properties = schema["properties"]?.object ?? [:]
            if schema["additionalProperties"] != .bool(false) {
                problems.append("\(path): object is not closed")
            }
            for name in schema["required"]?.strings ?? [] where properties[name] == nil {
                problems.append("\(path): required \(name) is not a property")
            }
            for name in properties.keys.sorted() {
                if let child = properties[name]?.object {
                    inspect(child, at: "\(path)/properties/\(name)", problems: &problems, referenced: &referenced)
                }
            }
        }
        if let items = schema["items"]?.object {
            inspect(items, at: "\(path)/items", problems: &problems, referenced: &referenced)
        }
    }
}
