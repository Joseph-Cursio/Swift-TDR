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
/// other read target's root holds them. A complete read also knows how many targets there are, so a lone one
/// without its own folder takes the whole predefined directory (D26). Nothing is read when the manifest has a
/// syntax error, no `Package(...)` call, declares a function or member named after a target factory, or writes a
/// target's `name` or `path`.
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
    /// D26: each source or plugin directory that a read target takes whole, with the target's name.
    var wholeSourceDirectories: [String: String] = [:]
    /// D26: the read test target that takes `Tests/` whole without a `path:`.
    var wholeTestsOwner: String?
    /// D26: a read test target may take `Tests/` whole, but the read cannot tell which files there are its.
    var isTestsOwnerUnclear = false

    /// The literal targets of `manifest` (the text of a manifest `ManifestReader` does not read);
    /// `paths` pick a pathless target's predefined directory as D19 does.
    static func read(_ manifest: String, paths: [String], unlisted: [String] = []) -> Self {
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

        var read = Self(
            testTargets: [],
            claims: [],
            isComplete: finder.isComplete && finder.calls.contains { $0.declaration == .testTarget }
        )
        let predefined = PredefinedRoots(
            targets: read.isComplete ? finder.calls.map { ($0.name, $0.declaration) } : [],
            toolsVersion: ManifestToolsVersion(manifest: manifest),
            paths: paths,
            unlisted: unlisted
        )
        var tests: [SwiftPackageTarget] = []
        var testNames: Set<String> = []
        var claimed: Set<Claim> = []
        for call in finder.calls {
            let whole = read.takeWhole(call, among: finder.calls, predefined: predefined)
            let root = call.path.map(LayoutBuilder.normalisedPath) ?? whole
                ?? predefined.folder(of: call.name, declaration: call.declaration)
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
        read.testTargets = tests.sorted { ($0.root, $0.name) < ($1.root, $1.name) }
        read.claims = claimed.sorted { ($0.root, $0.name) < ($1.root, $1.name) }
        return read
    }

    /// D26: whether `call`'s target takes `directory` whole for certain. Not when a literal `path:` puts another target
    /// in it, whose files the convention cannot tell apart, or when another call gives this target a `path:` (the two
    /// branches of an `#if`), so which one holds is not known.
    private static func isClear(
        _ directory: String, for call: LiteralTargetCallFinder.Call, among calls: [LiteralTargetCallFinder.Call]
    ) -> Bool {
        !calls.contains { other in
            guard let root = other.path.map(LayoutBuilder.normalisedPath) else { return false }
            return other.name == call.name || root == directory || isPath(root, under: directory)
        }
    }

    /// D26: the directory that `call`'s target takes whole, recorded; `nil` when it takes none, or may but not for
    /// certain.
    private mutating func takeWhole(
        _ call: LiteralTargetCallFinder.Call, among calls: [LiteralTargetCallFinder.Call], predefined: PredefinedRoots
    ) -> String? {
        guard call.path == nil,
              let directory = predefined.wholeDirectory(for: call.name, declaration: call.declaration) else {
            return nil
        }
        let isClear = Self.isClear(directory, for: call, among: calls)
        if call.declaration == .testTarget, Self.isUnderTests(directory) {
            wholeTestsOwner = isClear ? call.name : nil
            isTestsOwnerUnclear = !isClear
        } else if call.declaration != .testTarget, isClear {
            wholeSourceDirectories[directory] = call.name
        }
        return isClear ? directory : nil
    }

    /// Whether a literal `path:` puts `target`, one of ``testTargets``, elsewhere than `Tests/<Name>`.
    func isMoved(_ target: SwiftPackageTarget) -> Bool {
        target.root != "Tests/\(target.name)" && target.name != wholeTestsOwner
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
