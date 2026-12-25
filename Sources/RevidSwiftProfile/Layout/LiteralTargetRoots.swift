import SwiftParser
import SwiftSyntax

/// D25 (IN-6, D19): what a manifest that is not static still says about its targets with string
/// literals, read (never run, NFR-8) to refine the convention fallback.
///
/// Every target call is read wherever it sits (``LiteralTargetCallFinder``); one with a literal `name:` and a
/// literal or absent `path:` has a root, computed as D19 does. A read `.testTarget` whose root is `Tests` or
/// under it holds its files under the convention, the longest root winning; when every call was read and one of
/// them is a `.testTarget` (``isComplete``), a path under `Tests/` that no read root holds belongs to no
/// target, and a read test target's literal `exclude:` and `resources:` paths are not its sources where no
/// other read target's root holds them. Nothing is read when the manifest has a syntax error, no `Package(...)`
/// call, declares a function or member named after a target factory, or writes a target's `name` or `path`.
struct LiteralTargetRoots: Hashable, Sendable {
    /// One read target, or one of them when a name is read with several roots.
    struct Claim: Hashable, Sendable {
        var root: String
        var name: String
    }

    /// The convention as D19 states it: nothing read.
    static let unread = Self(testTargets: [], claims: [], isComplete: false)

    /// Read test targets rooted at `Tests` or under it, sorted by root then name; when a name is read
    /// twice, its first root in source order.
    var testTargets: [SwiftPackageTarget]
    /// Every read call of any kind, sorted by root then name, equal ones once.
    var claims: [Claim]
    /// Every target call in the manifest has a literal name and a literal or absent path, no target
    /// factory is named other than as a call, and at least one `.testTarget` call was read (a manifest
    /// with none, such as `targets: makeTargets()`, builds its targets where the read cannot see).
    var isComplete: Bool

    /// The literal targets of `manifest` (the text of a manifest `ManifestReader` does not read);
    /// `paths` pick a pathless target's predefined directory as D19 does.
    static func read(_ manifest: String, paths: [String]) -> Self {
        let tree = Parser.parse(source: manifest)
        guard !tree.hasError else { return .unread }
        let packages = PackageCallFinder(viewMode: .sourceAccurate)
        packages.walk(tree)
        let declared = ManifestDeclarations(tree)
        let declarations: [DeclaredTarget.Declaration] = [
            .target, .testTarget, .executableTarget, .macro, .plugin, .systemLibrary, .binaryTarget,
        ]
        let factories = Set(declarations.map(\.rawValue))
        guard !packages.packageCalls.isEmpty,
              declared.bareNames.isDisjoint(with: factories),
              declared.memberNames.isDisjoint(with: factories) else {
            return .unread
        }
        let finder = LiteralTargetCallFinder()
        finder.walk(tree)
        guard !finder.writesNameOrPath else { return .unread }

        let topLevel = Set(paths.compactMap { $0.split(separator: "/", omittingEmptySubsequences: true).first })
        var tests: [SwiftPackageTarget] = []
        var testNames: Set<String> = []
        var claimed: Set<Claim> = []
        for call in finder.calls {
            let directories = LayoutBuilder.predefinedDirectories(for: call.declaration)
            let parent = directories.first { topLevel.contains(Substring($0)) } ?? directories[0]
            let root = call.path.map(LayoutBuilder.normalisedPath) ?? "\(parent)/\(call.name)"
            claimed.insert(Claim(root: root, name: call.name))
            guard call.declaration == .testTarget, isUnderTests(root), testNames.insert(call.name).inserted else {
                continue
            }
            // A list that names the root itself, `.process(".")`, would leave the target no source.
            let leftOut = LayoutBuilder.packagePaths(finder.leftOutPaths(of: call.name), under: root)
            tests.append(SwiftPackageTarget(
                name: call.name, kind: .test, root: root, excluded: leftOut.filter { $0 != root },
                dependentTestModules: []
            ))
        }
        return Self(
            testTargets: tests.sorted { ($0.root, $0.name) < ($1.root, $1.name) },
            claims: claimed.sorted { ($0.root, $0.name) < ($1.root, $1.name) },
            isComplete: finder.isComplete && finder.calls.contains { $0.declaration == .testTarget }
        )
    }

    /// The read test target whose root holds `path` (normalised, package-relative), the longest root.
    func testTarget(holding path: String) -> SwiftPackageTarget? {
        testTargets
            .filter { Self.isPath(path, under: $0.root) }
            .max { ($0.root.count, $1.name) < ($1.root.count, $0.name) }
    }

    /// Whether `owner`, the read test target that holds `path`, leaves it out. Any other target whose root holds the
    /// path, or a call that was not read, may build what `owner` excludes, so then the answer is no.
    func isLeftOut(_ path: String, of owner: SwiftPackageTarget) -> Bool {
        isComplete && owner.excluded.contains { path == $0 || Self.isPath(path, under: $0) }
            && claims.filter { Self.isPath(path, under: $0.root) } == [Claim(root: owner.root, name: owner.name)]
    }

    /// Whether every target call was read and none of their roots holds `path`.
    func isUnclaimed(_ path: String) -> Bool {
        isComplete && !claims.contains { Self.isPath(path, under: $0.root) }
    }

    /// Whether `root` is `Tests` or a directory under it.
    private static func isUnderTests(_ root: String) -> Bool {
        root == "Tests" || root.hasPrefix("Tests/")
    }

    /// Whether `path` lies inside the directory `root` (`""` is the package root).
    private static func isPath(_ path: String, under root: String) -> Bool {
        root.isEmpty || path.hasPrefix(root + "/")
    }
}
