import TDReviewCore

/// D6: the tests of an XCTest class that is gone, found in a type that holds no tests: the class was renamed, or
/// moved to another target, and stopped being an XCTest class in the same change.
///
/// Such a type declares a method with the name and the body of a test the class declared. A method no type had at
/// base counts, and one that nothing at head names: tests that became the steps of another test still run. Each type
/// stands for the one gone class it shares the most methods with.
enum RenamedClassScan {
    private struct Match {
        var gone: TestKey
        var type: TestKey
        var functions: [UndiscoveredFunction]

        /// The most methods first, then by name (NFR-1).
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            if lhs.functions.count != rhs.functions.count { return lhs.functions.count > rhs.functions.count }
            return lhs.gone == rhs.gone ? lhs.type < rhs.type : lhs.gone < rhs.gone
        }
    }

    /// Those methods, under the keys the tests had, for ``InventorySnapshot/unbuilt`` at head.
    static func functions(base: [ModuleScan], head: [ModuleScan]) -> [UndiscoveredFunction] {
        let before = Set(base.flatMap(\.plainTestMethods).map { [$0.key.name, $0.bodyHash] })
        let added = head.flatMap(\.plainTestMethods).filter { function in
            !function.isEmptyBody && !before.contains([function.key.name, function.bodyHash])
        }
        guard !added.isEmpty else {
            return []
        }
        let unused = added.filter { function in !head.contains { $0.uses(function.key.name) } }
        let types = Dictionary(grouping: unused) { typeKey($0.key) }
        var matches: [Match] = []
        for module in base {
            let declared = head.first { $0.module == module.module }?.index.declarations
            for path in module.index.xctestClasses where declared?[path] == nil {
                let tests = module.xctestMethods(ofClass: path)
                guard let gone = tests.first.map({ typeKey($0.key) }) else { continue }
                let bodies = Set(tests.map { [$0.key.name, $0.bodyHash] })
                for (type, methods) in types {
                    let functions = methods.filter { bodies.contains([$0.key.name, $0.bodyHash]) }
                    if !functions.isEmpty {
                        matches.append(Match(gone: gone, type: type, functions: functions))
                    }
                }
            }
        }
        var used: Set<TestKey> = []
        var found: [UndiscoveredFunction] = []
        for match in matches.sorted(by: Match.precedes) where used.isDisjoint(with: [match.gone, match.type]) {
            used.formUnion([match.gone, match.type])
            found += match.functions.map { function in
                var function = function
                (function.key.module, function.key.suitePath) = (match.gone.module, match.gone.suitePath)
                return function
            }
        }
        return found
    }

    /// The key of the type that declares `key`'s function.
    private static func typeKey(_ key: TestKey) -> TestKey {
        TestKey(module: key.module, suitePath: key.suitePath, name: "")
    }
}
