import TDReviewCore
import TDReviewSwiftProfile

/// §13.3's stratification inputs for one screened pull request: "dropped, silenced or modified
/// tests, or ... changed test-support, resource, snapshot or test-declaration paths (IN-6 classes;
/// a static diff screen, not a finding)", plus the PRs that add tests (VA-7's test change and VA-9's
/// "new and modified" rows count them, though §13.3's list does not), the PRs with no test change in
/// VA-7's sense and those with no test target at either side (the frame keeps test-less repositories
/// as a stratum).
///
/// The classification puts resources and snapshots in one IN-6 class (`resource/snapshot`), and
/// the screen declares no snapshot globs, so the two share one stratum here.
public enum ScreenStrata {
    /// Every stratum, in the order of ``strata(of:)``'s sorted output.
    public static let all = [
        dropped, modified, new, noTestChange, noTestTarget, resourceOrSnapshotPaths, silenced, supportAffected,
        testDeclaration, testSupportPaths,
    ]
    /// A row is Dropped.
    public static let dropped = "dropped"
    /// A row is Modified-structural, -assertive or -input, or Expectation-rerecorded.
    public static let modified = "modified"
    /// A row is New.
    public static let new = "new"
    /// VA-7's "no test change": no row is New, Modified-structural, -assertive or -input,
    /// Expectation-rerecorded, Dropped or Silenced. Support-affected rows (a `Package.swift` edit, D11)
    /// and test paths edited without changing any test (a reformat) are not test changes; the
    /// `support-affected`, `test-support-paths` and `resource-or-snapshot-paths` strata record those.
    public static let noTestChange = "no-test-change"
    /// Neither side has a test target.
    public static let noTestTarget = "no-test-target"
    /// A `resource/snapshot` path changed.
    public static let resourceOrSnapshotPaths = "resource-or-snapshot-paths"
    /// A row is Silenced.
    public static let silenced = "silenced"
    /// A row is Support-affected.
    public static let supportAffected = "support-affected"
    /// SW-9: a test or test-support target's declaration differs.
    public static let testDeclaration = "test-declaration"
    /// A `test-support` path changed.
    public static let testSupportPaths = "test-support-paths"

    /// The strata of `result`, sorted.
    public static func strata(of result: StaticScreenResult) -> [String] {
        let classes = result.classCounts.filter { $0.value > 0 }.keys
        let changed = result.changedPaths.filter { $0.value > 0 }.keys
        func hasClass(_ changeClass: ChangeClass) -> Bool {
            classes.contains(changeClass.rawValue)
        }
        func changedClass(_ pathClass: PathClass) -> Bool {
            changed.contains(pathClass.rawValue)
        }
        var strata: [String] = []
        if hasClass(.dropped) {
            strata.append(dropped)
        }
        if hasClass(.silenced) {
            strata.append(silenced)
        }
        if ChangeClass.allCases.contains(where: { ($0.isModified || $0 == .expectationRerecorded) && hasClass($0) }) {
            strata.append(modified)
        }
        if hasClass(.new) {
            strata.append(new)
        }
        if hasClass(.supportAffected) {
            strata.append(supportAffected)
        }
        if changedClass(.testSupport) {
            strata.append(testSupportPaths)
        }
        if changedClass(.resourceOrSnapshot) {
            strata.append(resourceOrSnapshotPaths)
        }
        if result.testDeclarationDiff == .differs {
            strata.append(testDeclaration)
        }
        let testChange = ChangeClass.allCases.contains { changeClass in
            (changeClass.isModified || [.expectationRerecorded, .new, .dropped, .silenced].contains(changeClass))
                && hasClass(changeClass)
        }
        if !testChange {
            strata.append(noTestChange)
        }
        if result.base.testTargets.isEmpty, result.head.testTargets.isEmpty {
            strata.append(noTestTarget)
        }
        return strata.sorted()
    }
}
