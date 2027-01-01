import SwiftParser
import TDReviewCore

/// §13.3's static diff screen for one pull request of the random-sample corpus: the
/// classification of the root package between two commits (``SwiftClassification``, with no
/// `.td-review.yml` declarations so every repository is screened alike), each side's manifest
/// facts, and SW-9's static manifest comparison (E91, the approximation of `dump-package`).
///
/// Everything is read from committed objects; no manifest, plugin or package code is run (D19,
/// NFR-8), and nothing is built.
public enum SwiftStaticScreen {
    /// The reasons of `ManifestDrift` that say the manifests cannot be compared, rather than
    /// name a field that differs.
    private static let notComparable: Set<String> = [
        "a revision has no manifest", ManifestDrift.changedDynamic, ManifestDrift.readsFiles,
    ]
    /// SW-9's per-target gates that mean the declaration itself differs.
    private static let declarationGates: Set<String> = ["target-declaration", "target-missing", "root"]

    /// Screens the package at `packagePrefix` between `base` and `head` (full SHAs).
    ///
    /// - Throws: ``MissingManifestError`` when neither commit has `Package.swift` there (D23);
    ///   `GitError` when git fails, for example when a commit is missing.
    public static func screen(
        repository: GitRepository,
        base: String,
        head: String,
        packagePrefix: String = ""
    ) throws -> StaticScreenResult {
        let analysis = try SwiftClassification.analyze(
            repository: repository, base: base, head: head, packagePrefix: packagePrefix, declarations: .empty
        )
        let result = analysis.result
        let drift = ManifestDrift(base: analysis.base.package, head: analysis.head.package)
        let packageLevel = drift.packageLevel
        let comparable = !packageLevel.contains(where: notComparable.contains)
        let declarationDiffers = drift.gated.values.contains(where: declarationGates.contains)
        var classCounts: [String: Int] = [:]
        for (changeClass, count) in result.classCounts {
            classCounts[changeClass.rawValue] = count
        }
        var changedPaths: [String: Int] = [:]
        for path in result.changedPaths {
            changedPaths[path.pathClass.rawValue, default: 0] += 1
        }
        return StaticScreenResult(
            base: side(analysis.base.package),
            head: side(analysis.head.package),
            classCounts: classCounts,
            randomisedRows: result.rows.count { $0.flags.contains(.randomisedInputs) },
            randomisedChangedRows: result.rows.count { row in
                row.flags.contains(.randomisedInputs) && addsOrModifies(row.changeClass)
            },
            changedPaths: changedPaths,
            manifestPackageLevel: packageLevel,
            gatedTargets: drift.gated,
            testDeclarationDiff: packageLevel.isEmpty ? (declarationDiffers ? .differs : .same) : .notCompared,
            inheritedFieldDiff: comparable ? (packageLevel.isEmpty ? .same : .differs) : .notCompared,
            firstPropertyLibraryTargets: PropertyTestLibrary.causeTargets(base: analysis.base, head: analysis.head)
        )
    }

    /// VA-9 (a)'s classes: a row the pull request adds (New) or modifies (Modified-structural, -assertive
    /// or -input, or Expectation-rerecorded, a changed expectation).
    static func addsOrModifies(_ changeClass: ChangeClass) -> Bool {
        changeClass == .new || changeClass.isModified || changeClass == .expectationRerecorded
    }

    /// One side's facts from its selected manifest, layout and paths.
    private static func side(_ package: SwiftPackageSide) -> StaticScreenSide {
        let manifests = package.paths.filter { path in
            !path.contains("/")
                && (path == "Package.swift" || (path.hasPrefix("Package@swift-") && path.hasSuffix(".swift")))
        }
        let text = package.manifest
        return StaticScreenSide(
            manifests: manifests.sorted(),
            selectedManifest: text == nil ? nil : package.manifestName,
            toolsVersion: text.map(toolsVersion),
            packageResolved: package.paths.contains("Package.resolved"),
            tdReviewConfig: package.paths.contains(".td-review.yml"),
            testTargets: package.layout.testModules,
            layoutStatic: package.layout.targets != nil,
            manifestStatic: text.map { ManifestDigest($0).isStatic } ?? false,
            propertyLibrary: text.map { PropertyTestLibrary.namesLibrary(Parser.parse(source: $0)) } ?? false
        )
    }

    /// SwiftPM's reading of a manifest's tools version (E84) as text.
    private static func toolsVersion(_ manifest: String) -> String {
        switch ManifestToolsVersion(manifest: manifest) {
        case .version(let parts): parts.map(String.init).joined(separator: ".")
        case .unmarked: "unmarked"
        case .malformed: "malformed"
        }
    }
}
