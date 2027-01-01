/// E142: which head tests may have taken over from a test that is gone. A hint for the reader, never a match (ID-5).
enum PossibleReplacements {
    /// More candidates than this say nothing about any one of them.
    static let limit = 3

    /// For each of `dropped`, the tests of `added` in its module that check everything of the production code that it
    /// checked, by name. When some of them have its name too, in another spelling (`testTotal` and `total()`), only
    /// those.
    static func find(
        dropped: [InventoryEntry], added: [InventoryEntry], comparator: any BodyComparator
    ) -> [[TestKey]] {
        let modules = Set(dropped.map(\.key.module)).intersection(added.map(\.key.module))
        guard !modules.isEmpty else {
            return dropped.map { _ in [] }
        }
        let new = added.filter { modules.contains($0.key.module) }
            .map { (key: $0.key, checked: comparator.checkedNames(of: $0)) }
        return dropped.map { old in
            let candidates = new.filter { test in test.key.module == old.key.module }
            let checked = candidates.isEmpty ? [] : comparator.checkedNames(of: old)
            guard !checked.isEmpty else {
                return []
            }
            // A test declared again in another branch of an `#if` has the same key, which tells the reader nothing.
            let keys = candidates.filter { $0.key != old.key && checked.isSubset(of: $0.checked) }.map(\.key)
            let sameName = keys.filter { plainName($0) == plainName(old.key) }
            let named = Set(sameName.isEmpty ? keys : sameName)
            return named.count > limit ? [] : named.sorted()
        }
    }

    /// The tests of `function`'s suite and of its framework that reach it at head: `function` is a removed test's
    /// unchanged body, which the runner no longer finds (D6).
    static func callers(of function: TestKey, framework: String, in head: [InventoryEntry]) -> [TestKey] {
        let name = String(function.name.prefix { $0 != "(" })
        let member = ContextMember.declaration(suitePath: function.suitePath, name: name)
        let keys = head.filter { test in
            test.key.module == function.module && test.key.suitePath == function.suitePath
                && test.framework == framework && test.contextMembers.contains(member)
        }
        .map(\.key)
        return Set(keys).sorted()
    }

    /// `total` for `testTotal`, `test_total`, `total()` and `total(of:)`.
    private static func plainName(_ key: TestKey) -> String {
        let name = key.name.prefix { $0 != "(" }.lowercased().filter { $0 != "_" }
        return name.hasPrefix("test") && name.count > 4 ? String(name.dropFirst(4)) : name
    }
}
