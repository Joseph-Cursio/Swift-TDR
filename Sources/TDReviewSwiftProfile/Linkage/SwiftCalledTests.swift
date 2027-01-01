import SwiftParser
import SwiftSyntax
import TDReviewCore

/// E123 (#40): the tests of one test target that a call in it is of. A test is no helper (``SwiftHelperIndex``), since
/// a name it shares with something else (`Cart().total`) doesn't call it. So it is reached only by a call that Swift's
/// lookup leads to it: in the type the call is written in, with what it inherits
/// (``ModuleTypeIndex/lookupTypes(of:)``), then in each type around it, then at file scope, stopping at the first that
/// declares the name, or that has members the target doesn't show. The arguments must fit.
struct SwiftCalledTests {
    /// The files of one test target.
    struct Files {
        /// Its own. Only a call in them can be of a test: a test-support target doesn't see the tests.
        var tests: [String]
        /// Those of its test-support targets too, whose types it may inherit from.
        var all: [String]
    }

    private struct Declared {
        var file: String
        var place: SwiftFunctionPlace
        var isTest: Bool
        /// Only `file` sees it, by its own access or by that of a type around it.
        var isFilePrivate = false
    }

    private let callers: Set<String>
    /// Dotted type path (empty at file scope) → name → the functions declared there.
    private var functions: [String: [String: [Declared]]] = [:]
    /// Dotted type path → name → the files that declare such a property, enum case or type there, and whether only the
    /// file sees it.
    private var otherMembers: [String: [String: [(file: String, isFilePrivate: Bool)]]] = [:]
    private var types = ModuleTypeIndex()
    private var testNames: Set<String> = []

    /// No call in the target is of a test.
    var isEmpty: Bool { testNames.isEmpty }

    /// - Parameters:
    ///   - files: The target's files.
    ///   - references: What each file declares and calls.
    ///   - sources: Each file's text.
    ///   - tests: The inventory's test functions, by file and span.
    init(
        files: Files,
        references: [String: SwiftFileReferences],
        sources: [String: String],
        tests: Set<SwiftHelperDeclaration>
    ) {
        callers = Set(files.tests)
        let paths = Set(files.all).sorted()
        var declared: [Declared] = []
        for file in paths {
            for place in references[file]?.functions ?? [] {
                let isTest = tests.contains(SwiftHelperDeclaration(file: file, span: place.span))
                declared.append(Declared(file: file, place: place, isTest: isTest))
            }
        }
        let names = Set(declared.filter(\.isTest).map(\.place.name))
        // Few targets have a test that calls another, and only they need their types read.
        guard callers.contains(where: { references[$0]?.calls(anyOf: names) == true }) else { return }
        testNames = names
        types = ModuleTypeIndexer.index(paths.compactMap { file in
            sources[file].map { (path: file, tree: Parser.parse(source: $0)) }
        })
        for file in paths {
            for member in references[file]?.otherMembers ?? [] {
                let isFilePrivate = member.isFilePrivate || isPrivate(member.scope, to: file)
                otherMembers[member.scope.path, default: [:]][member.name, default: []].append((file, isFilePrivate))
            }
        }
        for var function in declared where names.contains(function.place.name) {
            function.isFilePrivate = function.place.isFilePrivate || isPrivate(function.place.scope, to: function.file)
            functions[function.place.scope.path, default: [:]][function.place.name, default: []].append(function)
        }
    }

    /// The tests that `site`, a call written in `file`, may be of. Several for `#if` twins and for overloads that
    /// labels don't tell apart.
    func tests(calledBy site: SwiftCallSite, in file: String) -> [SwiftHelperDeclaration] {
        guard testNames.contains(site.name), callers.contains(file) else { return [] }
        return found(by: site, in: file)
            .filter { $0.isTest && $0.place.signature.mayAccept(site.call) }
            .map { SwiftHelperDeclaration(file: $0.file, span: $0.place.span, isCalled: true) }
    }

    private func found(by site: SwiftCallSite, in file: String) -> [Declared] {
        let own = types.lookupTypes(of: site.scope.path)
        switch site.receiver {
        case .bare:
            for type in site.scope.types {
                let around = types.lookupTypes(of: type)
                let members = members(named: site.name, of: around, from: file)
                let isHidden = around.contains { declaresOther(site.name, in: $0, seenFrom: file) }
                if !members.isEmpty || isHidden || hasUnseenMembers(type) { return members }
            }
            return members(named: site.name, of: [""], from: file)

        case .ownType:
            return members(named: site.name, of: own, from: file)

        case .superclass:
            return members(named: site.name, of: Array(own.dropFirst()), from: file)

        case .type(let path):
            let around = site.scope.types.flatMap { types.lookupTypes(of: $0) }
            let candidates = around.map { ModuleTypeIndex.key([$0, path]) } + [path]
            guard let type = candidates.first(where: { isNamed($0, seenFrom: file) }) else { return [] }
            return members(named: site.name, of: types.lookupTypes(of: type), from: file)
        }
    }

    /// What `types`, the nearest first, declare of `name` and `file` sees, but for what a nearer one replaces.
    private func members(named name: String, of types: [String], from file: String) -> [Declared] {
        var found: [Declared] = []
        for type in types {
            let inherited = (functions[type]?[name] ?? []).filter { function in
                (!function.isFilePrivate || function.file == file)
                    && !found.contains { $0.place.signature.replaces(function.place.signature) }
            }
            found += inherited
        }
        return found
    }

    private func declaresOther(_ name: String, in type: String, seenFrom file: String) -> Bool {
        otherMembers[type]?[name]?.contains { !$0.isFilePrivate || $0.file == file } == true
    }

    /// Whether `file` sees something but a function at the dotted `path`.
    private func isNamed(_ path: String, seenFrom file: String) -> Bool {
        let names = path.split(separator: ".").map(String.init)
        // A name is declared without its backticks; a path keeps them.
        guard let name = names.last?.filter({ $0 != "`" }) else { return false }
        return declaresOther(name, in: ModuleTypeIndex.key(names.dropLast()), seenFrom: file)
    }

    /// Whether a type of `scope` is declared private in `file`.
    private func isPrivate(_ scope: SwiftLexicalScope, to file: String) -> Bool {
        scope.types.contains { type in
            types.declarations[type]?.contains { $0.isFilePrivate && $0.placement.file == file } == true
        }
    }

    /// Whether the type at `path` may have members the target doesn't declare: it is of another module, or a class that
    /// first inherits a type there, which may be its superclass. `XCTestCase` and `NSObject` are known.
    private func hasUnseenMembers(_ path: String) -> Bool {
        guard types.isDeclared(path) else { return !ModuleTypeIndex.xctestCaseNames.contains(path) }
        return !types.ancestry(ofClass: path).outside.isEmpty
    }
}
