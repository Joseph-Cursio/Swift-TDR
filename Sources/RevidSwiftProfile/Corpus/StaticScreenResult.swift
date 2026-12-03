/// What ``SwiftStaticScreen`` reads from one pull request's pair of commits: each side's package
/// facts, the classification's class counts and changed-path classes (CL-1, IN-6), and SW-9's
/// static manifest comparison (E91). Every map is keyed by a raw value or a target name, so its
/// encoding sorts (NFR-1).
public struct StaticScreenResult: Hashable, Sendable {
    /// The base revision's package facts.
    public var base: StaticScreenSide
    /// The head revision's package facts.
    public var head: StaticScreenSide
    /// Rows per change class (`ChangeClass` raw values), zero counts left out.
    public var classCounts: [String: Int]
    /// Rows flagged `randomised-inputs` (§11.2, D16), any class: the package's property tests at the
    /// pair, a prevalence count, not VA-9 (a).
    public var randomisedRows: Int
    /// VA-9 (a): rows flagged `randomised-inputs` that the pull request adds or modifies (New,
    /// Modified-structural, -assertive or -input, or Expectation-rerecorded).
    public var randomisedChangedRows: Int
    /// Changed paths per IN-6 class (`PathClass` raw values), zero counts left out.
    public var changedPaths: [String: Int]
    /// SW-9's package-level reasons, verbatim and in their order: differences every target
    /// inherits, or why the manifests cannot be compared. Empty when the targets were compared.
    public var manifestPackageLevel: [String]
    /// SW-9's per-target gates (test and test-support targets) with their reason; empty under a
    /// package-level reason, since the targets are then not compared.
    public var gatedTargets: [String: String]
    /// Whether a test or test-support target's declaration differs (SW-9: `target-declaration`,
    /// `target-missing` or `root`); not compared under a package-level reason.
    public var testDeclarationDiff: StaticComparison
    /// Whether a package-level field every target inherits differs (SW-9: the tools version, a
    /// compared `Package(...)` argument, code outside `Package(...)`); not compared when the
    /// manifests cannot be compared (a revision without a manifest, a changed manifest that is not
    /// static, or one that reads files).
    public var inheritedFieldDiff: StaticComparison
    /// VA-9 (d), E98: the test targets that gain the repository's first property-test library.
    public var firstPropertyLibraryTargets: [String]

    /// A result of the given values.
    public init(
        base: StaticScreenSide,
        head: StaticScreenSide,
        classCounts: [String: Int],
        randomisedRows: Int,
        randomisedChangedRows: Int,
        changedPaths: [String: Int],
        manifestPackageLevel: [String],
        gatedTargets: [String: String],
        testDeclarationDiff: StaticComparison,
        inheritedFieldDiff: StaticComparison,
        firstPropertyLibraryTargets: [String]
    ) {
        self.base = base
        self.head = head
        self.classCounts = classCounts
        self.randomisedRows = randomisedRows
        self.randomisedChangedRows = randomisedChangedRows
        self.changedPaths = changedPaths
        self.manifestPackageLevel = manifestPackageLevel
        self.gatedTargets = gatedTargets
        self.testDeclarationDiff = testDeclarationDiff
        self.inheritedFieldDiff = inheritedFieldDiff
        self.firstPropertyLibraryTargets = firstPropertyLibraryTargets
    }
}
