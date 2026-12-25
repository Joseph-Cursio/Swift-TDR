/// D9 (#48): where the members that a type inherits are declared.
extension ModuleTypeIndex {
    /// D9 (#48): the types whose members a type has, as far as the target's sources tell: itself, its superclasses,
    /// nearest first, `XCTestCase` for an XCTest class, then the protocols they adopt. One the target doesn't declare
    /// is spelled as written.
    func lookupTypes(of path: String) -> [String] {
        memberTypes[path] ?? [path]
    }

    /// Whether the target declares the type or protocol at `path`.
    func isDeclared(_ path: String) -> Bool {
        declarations[path] != nil || protocols.contains(path)
    }

    /// D9: ``lookupTypes(of:)`` as ``finish()`` works it out.
    func typesWithMembers(of path: String) -> [String] {
        var types = [path] + ancestors(of: path) + (xctestClasses.contains(path) ? ["XCTestCase"] : [])
        var (next, seen) = (0, Set(types))
        while next < types.count {
            let inherited = (inheritedNames[types[next]] ?? []).flatMap(inheritedPaths)
            types += inherited.filter { seen.insert($0).inserted }
            next += 1
        }
        return types
    }

    /// The types one entry of an inheritance clause names: several for `P & Q`.
    private func inheritedPaths(_ entry: Alias) -> [String] {
        entry.text.split(separator: "&").map { part in
            let name = Self.stripped(String(part))
            let candidates = (0...entry.scope.count).reversed().map { Self.key(Array(entry.scope.prefix($0)) + [name]) }
            return candidates.first(where: isDeclared) ?? name
        }
    }
}
