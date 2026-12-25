/// What every file of one test target declares about its types, so that one file's tests
/// can see declarations in another (D4, D6, D15, D21, SW-7, SW-12).
///
/// Type paths are dotted (`Outer.Inner`). Built by ``ModuleTypeIndexer``; ``finish()``
/// decides which classes are XCTest classes:
/// - a class whose superclass chain inside the target reaches `XCTestCase` is one;
/// - when the chain leaves the target (the top superclass is not declared in it), the class
///   is assumed to be one if it or an ancestor in the target declares a `test*` method
///   (D21; counted in ``assumedClassCount`` for the snapshot note);
/// - a superclass text naming a protocol declared in the target, a well-known standard
///   library protocol, `NSObject`, or a non-class type of the target means "no superclass".
/// Typealiases declared in the target are followed (`typealias TC = XCTestCase`). A class or
/// typealias that `#if` clauses declare several times is judged by a declaration that may make it a
/// test class, if there is one.
struct ModuleTypeIndex {
    /// One primary declaration (not an extension) of a type.
    struct Declaration {
        var isClass: Bool
        /// D4: the declaring file and the `#if` clauses enclosing the declaration.
        var placement = Placement(file: "", clauses: [])
        /// The first inherited type's text, for classes.
        var superclassText: String?
        /// The enclosing type path, for resolving the superclass name.
        var scope: [String]
        /// D9 (#42): `private` or `fileprivate`, so that only its own file sees the type.
        var isFilePrivate = false
        /// SW-10 (#48): another module of the package sees the type without `@testable`.
        var isExported = false
    }

    /// D4: where a declaration sits: its file and the `#if` clauses around it, outermost first.
    struct Placement {
        var file: String
        var clauses: [EnclosingIfClause]
    }

    /// A typealias target and the scope it was declared in.
    struct Alias {
        var text: String
        var scope: [String]
    }

    private enum Superclass: Equatable {
        case noSuperclass
        case xctestCase
        case inTarget(String)
        case outside
    }

    /// What a class may list first that never makes it an XCTest class: protocols, and `NSObject`.
    private static let neverTestClasses: Set<String> = [
        "Sendable", "Hashable", "Equatable", "Comparable", "Codable", "Decodable", "Encodable",
        "Identifiable", "CustomStringConvertible", "CustomDebugStringConvertible", "Error", "AnyObject",
        "NSObject", "Foundation.NSObject", "ObjectiveC.NSObject",
    ]

    private static let xctestCaseNames: Set<String> = ["XCTestCase", "XCTest.XCTestCase"]

    var declarations: [String: [Declaration]] = [:]
    /// D4: `@Suite` silencing traits of each type's primary declaration.
    var suiteMarkers: [String: [SilenceMarker]] = [:]
    /// D15: types whose primary declaration has `@available`.
    var availabilityPaths: Set<String> = []
    /// D6: types with an `@Suite` attribute or `@Test` members in any declaration or extension.
    var testContextPaths: Set<String> = []
    /// D21: types declaring at least one `test*`-shaped method, in the type or an extension.
    var testMethodPaths: Set<String> = []
    /// D4: `XCTSkip` / `XCTExpectFailure` occurrences in each type's setUp and init bodies.
    var setUpMarkers: [String: [SilenceMarker]] = [:]
    /// Every declaration of each alias: `#if` clauses may declare one several times.
    var typealiases: [String: [Alias]] = [:]
    var protocols: Set<String> = []
    /// D9 (#48): what the declarations and extensions of each type, and each protocol, name as inherited.
    var inheritedNames: [String: [Alias]] = [:]
    /// SW-10 (#48): file → each module it imports as a whole → whether `@testable`.
    var imports: [String: [String: Bool]] = [:]

    /// D21: the XCTest classes, set by ``finish()``.
    private(set) var xctestClasses: Set<String> = []
    /// D21: XCTest classes accepted only by the superclass-outside-the-target assumption.
    private(set) var assumedClassCount = 0
    private var ancestorsByClass: [String: [String]] = [:]
    /// The types whose members each type has, itself first; none for a type that inherits nothing.
    private var memberTypes: [String: [String]] = [:]

    /// Decides XCTest classes and ancestor chains once every file is indexed.
    mutating func finish() {
        var classes: Set<String> = []
        var assumed = 0
        var chains: [String: [String]] = [:]
        for path in declarations.keys.sorted() where isClass(path) {
            let chain = ancestorChain(of: path)
            chains[path] = chain
            let top = chain.last ?? path
            switch superclass(of: top) {
            case .xctestCase:
                classes.insert(path)

            case .outside:
                if ([path] + chain).contains(where: testMethodPaths.contains) {
                    classes.insert(path)
                    assumed += 1
                }

            case .noSuperclass, .inTarget:
                break
            }
        }
        xctestClasses = classes
        assumedClassCount = assumed
        ancestorsByClass = chains
        for path in Set(inheritedNames.keys).union(classes) {
            memberTypes[path] = typesWithMembers(of: path)
        }
    }

    /// D6: reads the types at `paths` as XCTest classes, whatever they inherit from now.
    mutating func treatAsXCTestClasses(_ paths: Set<String>) {
        xctestClasses.formUnion(paths)
    }

    /// The types that hold tests: Swift Testing suites and XCTest classes.
    var suitePaths: Set<String> { testContextPaths.union(xctestClasses) }

    /// D21: the type at `path` is an XCTest class.
    func isXCTestClass(_ path: [String]) -> Bool {
        xctestClasses.contains(Self.key(path))
    }

    /// SW-7: superclasses of an XCTest class inside the target, nearest first.
    func ancestors(of classPath: String) -> [String] {
        ancestorsByClass[classPath] ?? []
    }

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

    /// D4: `@Suite` silencing traits of the type and every enclosing type, outermost first.
    func suiteMarkers(for path: [String]) -> [SilenceMarker] {
        prefixes(of: path).flatMap { suiteMarkers[$0] ?? [] }
    }

    /// D15: the type or an enclosing type has `@available` on its primary declaration.
    func hasAvailability(_ path: [String]) -> Bool {
        prefixes(of: path).contains(where: availabilityPaths.contains)
    }

    /// D6: functions without `@Test` in this type are undiscovered candidates.
    func isTestContext(_ path: [String]) -> Bool {
        testContextPaths.contains(Self.key(path))
    }

    /// D4: the `#if` clauses around an inherited XCTest identity: those of the declaring
    /// method, then of the concrete subclass and every intermediate class down to the
    /// declaring ancestor, each clause once (the same clause chain in the same file is one).
    func inheritedClauses(
        method: Placement,
        subclass classPath: String,
        declaringAncestor ancestor: String
    ) -> [EnclosingIfClause] {
        let chain = [classPath] + ancestors(of: classPath).prefix { $0 != ancestor }
        let placements = [method] + chain.compactMap { path in
            declarations[path]?.first(where: \.isClass)?.placement
        }
        var seen: Set<[String]> = []
        var clauses: [EnclosingIfClause] = []
        for placement in placements {
            for depth in placement.clauses.indices {
                let key = [placement.file] + placement.clauses.prefix(depth + 1).map(\.displayText)
                if seen.insert(key).inserted {
                    clauses.append(placement.clauses[depth])
                }
            }
        }
        return clauses
    }

    /// D4: setUp / init markers of the type and, for a class, its ancestors in the target.
    func setUpMarkers(for path: [String]) -> [SilenceMarker] {
        let typePath = Self.key(path)
        return ([typePath] + ancestors(of: typePath)).flatMap { setUpMarkers[$0] ?? [] }
    }

    static func key(_ path: [String]) -> String {
        path.joined(separator: ".")
    }

    // MARK: Inherited members

    private func typesWithMembers(of path: String) -> [String] {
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

    // MARK: Superclass resolution

    private func isClass(_ path: String) -> Bool {
        declarations[path]?.contains(where: \.isClass) == true
    }

    private func ancestorChain(of path: String) -> [String] {
        var chain: [String] = []
        var visited: Set<String> = [path]
        var current = path
        while case let .inTarget(parent) = superclass(of: current), visited.insert(parent).inserted {
            chain.append(parent)
            current = parent
        }
        return chain
    }

    /// D21: `#if` clauses may declare a class several times (`Base: NSObject` on one platform and
    /// `Base: XCTestCase` on the others): the first declaration that may make it a test class decides, else the first
    /// with a superclass.
    private func superclass(of path: String) -> Superclass {
        let found = superclasses(of: path)
        guard let first = found.first, found.contains(where: { $0 != first }) else {
            return found.first ?? .noSuperclass
        }
        let testClass = found.first { superclass in
            var visited: Set<String> = [path]
            return mayMakeTestClass(superclass, visited: &visited)
        }
        return testClass ?? found.first { $0 != .noSuperclass } ?? .noSuperclass
    }

    /// What each declaration of the class at `path` names.
    private func superclasses(of path: String) -> [Superclass] {
        (declarations[path] ?? []).filter(\.isClass).flatMap { declaration in
            declaration.superclassText.map { resolve($0, scope: declaration.scope, depth: 0) } ?? []
        }
    }

    /// Its chain reaches `XCTestCase` or leaves the target. Each class is looked into once (`visited`).
    private func mayMakeTestClass(_ superclass: Superclass, visited: inout Set<String>) -> Bool {
        switch superclass {
        case .noSuperclass:
            return false

        case .outside, .xctestCase:
            return true

        case .inTarget(let path):
            guard visited.insert(path).inserted else {
                return false
            }
            for parent in superclasses(of: path) where mayMakeTestClass(parent, visited: &visited) {
                return true
            }
            return false
        }
    }

    /// What `rawText` names: one answer, or one for each declaration of a typealias, the last first.
    private func resolve(_ rawText: String, scope: [String], depth: Int) -> [Superclass] {
        let text = Self.stripped(rawText)
        if Self.xctestCaseNames.contains(text) {
            return [.xctestCase]
        }
        for length in stride(from: scope.count, through: 0, by: -1) {
            let candidate = Self.key(Array(scope.prefix(length)) + [text])
            if isClass(candidate) {
                return [.inTarget(candidate)]
            }
            if protocols.contains(candidate) || declarations[candidate] != nil {
                return [.noSuperclass]
            }
            if let aliases = typealiases[candidate], depth < 8 {
                return aliases.reversed().flatMap { resolve($0.text, scope: $0.scope, depth: depth + 1) }
            }
        }
        return [Self.neverTestClasses.contains(text) ? .noSuperclass : .outside]
    }

    /// `@unchecked Sendable` → `Sendable`; `Base<Int>` → `Base`.
    private static func stripped(_ text: String) -> String {
        var result = text
        if result.hasPrefix("@unchecked ") {
            result = String(result.dropFirst("@unchecked ".count))
        }
        if let angle = result.firstIndex(of: "<") {
            result = String(result[..<angle])
        }
        return result.filter { !$0.isWhitespace }
    }

    private func prefixes(of path: [String]) -> [String] {
        path.indices.map { Self.key(Array(path.prefix($0 + 1))) }
    }
}
