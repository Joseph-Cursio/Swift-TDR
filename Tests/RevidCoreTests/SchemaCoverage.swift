import Foundation

/// Which of the schema's optional properties documents reach (E54): names are
/// `<definition or inline path>/<property>`, e.g. `Cell/full_run`, `#/schema_version`.
struct SchemaCoverage {
    let validator: SchemaValidator

    /// Every optional property the schema declares.
    func optionalProperties() -> Set<String> {
        var found: Set<String> = []
        collect(validator.root, at: "#", into: &found)
        for (name, definition) in validator.definitions {
            if let members = definition.object {
                collect(members, at: name, into: &found)
            }
        }
        return found
    }

    /// Every property present in `document`, named as ``optionalProperties()`` names them.
    func presentProperties(in document: Data) throws -> Set<String> {
        var found: Set<String> = []
        walk(try JSONDecoder().decode(JSONNode.self, from: document), validator.root, at: "#", into: &found)
        return found
    }

    private func collect(_ schema: [String: JSONNode], at location: String, into found: inout Set<String>) {
        let required = Set(schema["required"]?.strings ?? [])
        for (name, child) in schema["properties"]?.object ?? [:] {
            if !required.contains(name) {
                found.insert("\(location)/\(name)")
            }
            if let nested = child.object {
                collectNested(nested, at: "\(location)/\(name)", into: &found)
            }
        }
    }

    private func collectNested(_ schema: [String: JSONNode], at location: String, into found: inout Set<String>) {
        if schema["type"]?.string == "object" {
            collect(schema, at: location, into: &found)
        }
        if let items = schema["items"]?.object {
            collectNested(items, at: location, into: &found)
        }
    }

    private func walk(
        _ value: JSONNode, _ schema: [String: JSONNode], at location: String, into found: inout Set<String>
    ) {
        if let ref = schema["$ref"]?.string {
            let name = String(ref.dropFirst("#/$defs/".count))
            if let target = validator.definitions[name]?.object {
                walk(value, target, at: name, into: &found)
            }
            return
        }
        switch value {
        case .object(let members):
            let properties = schema["properties"]?.object ?? [:]
            for (name, member) in members {
                found.insert("\(location)/\(name)")
                if let child = properties[name]?.object {
                    walk(member, child, at: "\(location)/\(name)", into: &found)
                }
            }

        case .array(let elements):
            if let items = schema["items"]?.object {
                for element in elements {
                    walk(element, items, at: location, into: &found)
                }
            }

        default:
            break
        }
    }
}
