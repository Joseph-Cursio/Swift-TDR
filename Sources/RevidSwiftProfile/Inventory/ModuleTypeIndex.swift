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
///   library protocol, or a non-class type of the target means "no superclass".
/// Typealiases declared in the target are followed (`typealias TC = XCTestCase`).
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

    /// Protocols a class may list first that are never superclasses.
    private static let wellKnownProtocols: Set<String> = [
        "Sendable", "Hashable", "Equatable", "Comparable", "Codable", "Decodable", "Encodable",
        "Identifiable", "CustomStringConvertible", "CustomDebugStringConvertible", "Error", "AnyObject",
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
    var typealiases: [String: Alias] = [:]
    var protocols: Set<String> = []

    /// D21: the XCTest classes, set by ``finish()``.
    private(set) var xctestClasses: Set<String> = []
    /// D21: XCTest classes accepted only by the superclass-outside-the-target assumption.
    private(set) var assumedClassCount = 0
    private var ancestorsByClass: [String: [String]] = [:]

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
    }

    /// D21: the type at `path` is an XCTest class.
    func isXCTestClass(_ path: [String]) -> Bool {
        xctestClasses.contains(Self.key(path))
    }

    /// SW-7: superclasses of an XCTest class inside the target, nearest first.
    func ancestors(of classPath: String) -> [String] {
        ancestorsByClass[classPath] ?? []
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

    private func superclass(of path: String) -> Superclass {
        guard let declaration = declarations[path]?.first(where: { $0.isClass && $0.superclassText != nil }),
              let text = declaration.superclassText else {
            return .noSuperclass
        }
        return resolve(text, scope: declaration.scope, depth: 0)
    }

    private func resolve(_ rawText: String, scope: [String], depth: Int) -> Superclass {
        let text = Self.stripped(rawText)
        if Self.xctestCaseNames.contains(text) {
            return .xctestCase
        }
        for length in stride(from: scope.count, through: 0, by: -1) {
            let candidate = Self.key(Array(scope.prefix(length)) + [text])
            if isClass(candidate) {
                return .inTarget(candidate)
            }
            if protocols.contains(candidate) || declarations[candidate] != nil {
                return .noSuperclass
            }
            if let alias = typealiases[candidate], depth < 8 {
                return resolve(alias.text, scope: alias.scope, depth: depth + 1)
            }
        }
        return Self.wellKnownProtocols.contains(text) ? .noSuperclass : .outside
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
