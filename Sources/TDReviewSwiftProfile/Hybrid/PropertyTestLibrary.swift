import SwiftParser
import SwiftSyntax
import TDReviewCore

/// §12.10, VA-9 (d), E98: a repository's first property-test library, added as a new test-only
/// dependency. SW-9 gates the target whose declaration gained it, and the test targets behind it
/// when it is a test-support target (SW-10), so their first property tests get no discrimination
/// evidence; §12.10 discloses that where an R01 cell is HARNESS-INCOMPATIBLE for this cause.
///
/// The library recognised is the one whose `propertyCheck` D16 reads, swift-property-based: by its
/// product, `PropertyBased`, or by a `.product(package:)` naming its identity, directly or through
/// a `.package` declaration of the same manifest (its `name:`, or its URL's, path's or registry
/// ID's last component). Manifests are read from their syntax, never run (D19, NFR-8).
enum PropertyTestLibrary {
    /// Package identities that are property-test libraries.
    static let identities: Set<String> = [PropertyBasedPin.identity]
    /// Products of those libraries: the module that declares `propertyCheck` (D16), whatever
    /// identity a fork or a vendored copy gives its package. The library's own package is named
    /// the same.
    static let products: Set<String> = ["PropertyBased"]

    /// The test targets the cause applies to, sorted: test targets SW-9 gates for their own
    /// declaration (`target-declaration`, or `target-missing` for a target head adds) whose head
    /// declaration names a property-test library product, and the gated test targets that depend
    /// on a test-support target gated so; only when the base manifest names no property-test
    /// library at all and no base test reads as randomised (D16, whatever library it uses). Empty
    /// under a package-level gate, which is a different cause.
    static func causeTargets(base: SwiftRevisionAnalysis.Side, head: SwiftRevisionAnalysis.Side) -> [String] {
        guard let baseText = base.package.manifest, let headText = head.package.manifest,
              !namesLibrary(Parser.parse(source: baseText)),
              !base.snapshot.entries.contains(where: { $0.flags.contains(.randomisedInputs) }) else {
            return []
        }
        let drift = ManifestDrift(base: base.package, head: head.package)
        guard drift.packageLevel.isEmpty else {
            return []
        }
        let ownGates: Set<String> = ["target-declaration", "target-missing"]
        let carrying = targetsDeclaringLibrary(Parser.parse(source: headText))
            .filter { ownGates.contains(drift.gated[$0] ?? "") }
        let (old, new) = (PackageTargets(base.package), PackageTargets(head.package))
        var targets: Set<String> = []
        for name in carrying {
            if new.tests[name] != nil {
                targets.insert(name)
            }
            // SW-9's propagation: the test targets behind a gated support target.
            let dependents = (new.support[name]?.dependentTestModules ?? [])
                + (old.support[name]?.dependentTestModules ?? [])
            targets.formUnion(dependents.filter { drift.gated[$0] != nil })
        }
        return targets.sorted()
    }

    /// §12.10's line, when a row's R01 cell is HARNESS-INCOMPATIBLE in one of `targets`.
    static func disclosure(rows: [MatrixRow], targets: [String]) -> String? {
        let wanted = Set(targets)
        let shown = Set(rows.compactMap { row -> String? in
            guard case .harnessIncompatible = row.outcome(.r01), wanted.contains(row.key.module) else {
                return nil
            }
            return row.key.module
        }).sorted()
        guard !shown.isEmpty else {
            return nil
        }
        let libraries = identities.sorted().joined(separator: ", ")
        return "\(shown.joined(separator: ", ")): a first property-test library (\(libraries)) is a new "
            + "test-only dependency, so SW-9 makes its R01 and R10 cells HARNESS-INCOMPATIBLE: the repository's "
            + "first property tests get no discrimination evidence, and its dropped and support-affected rows "
            + "are Indeterminate as well (§12.10, VA-9)"
    }

    /// Whether the manifest names a property-test library anywhere: a `.package` dependency or a
    /// library product (dependency statements outside `Package(...)` too).
    static func namesLibrary(_ tree: SourceFileSyntax) -> Bool {
        let finder = LibraryCallFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        let aliases = libraryPackageNames(finder.calls)
        return !aliases.isEmpty || finder.calls.contains { isLibraryProduct($0, aliases: aliases) }
    }

    /// The targets (in `Package(targets:)` or appended) whose declaration names a property-test
    /// library product.
    static func targetsDeclaringLibrary(_ tree: SourceFileSyntax) -> Set<String> {
        let finder = LibraryCallFinder(viewMode: .sourceAccurate)
        finder.walk(tree)
        let aliases = libraryPackageNames(finder.calls)
        var names: Set<String> = []
        for call in finder.calls where ["target", "testTarget"].contains(memberName(call)) {
            guard let name = literal(call, "name") else {
                continue
            }
            let inner = LibraryCallFinder(viewMode: .sourceAccurate)
            inner.walk(call.arguments)
            if inner.calls.contains(where: { isLibraryProduct($0, aliases: aliases) }) {
                names.insert(name)
            }
        }
        return names
    }

    /// The names, lowercased, a `.product(package:)` may use for a property-test library declared
    /// among `calls`: each such `.package(...)`'s identity and its `name:`. A `.package` is the
    /// library when its URL's, path's or registry ID's last component is a library identity, or its
    /// `name:` is the library's own package name.
    static func libraryPackageNames(_ calls: [FunctionCallExprSyntax]) -> Set<String> {
        var names: Set<String> = []
        for call in calls where memberName(call) == "package" {
            let identity = ["url", "path", "id"].lazy.compactMap { literal(call, $0) }.first.map(lastComponent)
            let name = literal(call, "name")?.lowercased()
            let ownName = name.map { name in products.contains { $0.lowercased() == name } } ?? false
            if identity.map(isLibrary(identity:)) ?? false || ownName {
                names.formUnion([identity, name].compactMap(\.self))
            }
        }
        return names
    }

    /// A `.product(name:package:)` of a property-test library: its product name, or a `package:`
    /// that is a library identity or one of `aliases`.
    static func isLibraryProduct(_ call: FunctionCallExprSyntax, aliases: Set<String>) -> Bool {
        guard memberName(call) == "product" else {
            return false
        }
        if let product = literal(call, "name"), products.contains(product) {
            return true
        }
        guard let package = literal(call, "package") else {
            return false
        }
        return isLibrary(identity: package) || aliases.contains(package.lowercased())
    }

    /// A `.product(package:)` identity, or a registry identity ending in `.<identity>`.
    static func isLibrary(identity: String) -> Bool {
        let lowered = identity.lowercased()
        return identities.contains { lowered == $0 || lowered.hasSuffix(".\($0)") }
    }

    /// A URL, path or registry ID: whether its last component (`.git` dropped) is a library identity.
    static func isLibrary(location: String) -> Bool {
        isLibrary(identity: lastComponent(location))
    }

    /// A URL's, path's or registry ID's last component, lowercased, `.git` dropped.
    private static func lastComponent(_ location: String) -> String {
        var last = location.split(separator: "/").last.map { String($0).lowercased() } ?? ""
        if last.hasSuffix(".git") {
            last.removeLast(4)
        }
        return last
    }

    private static func memberName(_ call: FunctionCallExprSyntax) -> String? {
        call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
    }

    private static func literal(_ call: FunctionCallExprSyntax, _ label: String) -> String? {
        call.arguments.first { $0.label?.text == label }?
            .expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue
    }
}
