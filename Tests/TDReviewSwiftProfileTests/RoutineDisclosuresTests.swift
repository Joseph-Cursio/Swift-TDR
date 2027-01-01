import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E136: the exact words of the lines that the shortened provenance leaves out, and lines much like them that stay.
@Suite("Which header lines every ordinary run has")
struct RoutineDisclosuresTests {
    private static let rerun = "R11 ran the same selection, and those rows compare its selection cells (EX-6)"

    @Test("Ordinary lines", arguments: [
        ClassificationDisclosures.renameMatching, ClassificationDisclosures.supportScope,
        ClassificationDisclosures.notBuiltForPR, SwiftPackageLayout.testSupportNotInferredDisclosure,
        SwiftPackageLayout.staticManifestDisclosure(for: "Package@swift-6.0.swift"),
        "R01 ran 3 test(s), the rows meaningful in it (EX-2); \(rerun)",
        "R01 ran no test: no row is meaningful in it, so R11 ran no selection for it (EX-2, EX-6)",
    ])
    func ordinary(_ line: String) {
        #expect(RoutineDisclosures.among([line]) == [line])
    }

    @Test("Lines that say something of this run", arguments: [
        ClassificationDisclosures.supportScopeNarrowed, ClassificationDisclosures.manifestChanged,
        ClassificationDisclosures.seedsUnpinned, SwiftPackageLayout.conventionFallbackDisclosure(for: "Package.swift"),
        SwiftPackageLayout.productsNotStaticDisclosure,
        "base: \(SwiftPackageLayout.staticManifestDisclosure)",
        "head has paths that differ only in case (Tests/A: no row is meaningful in it, b.swift)",
        "R01 ran 3 of the 5 row(s) meaningful in it (EX-2); the other 2 were not run: 2 DNC(unit); \(rerun)",
        "R01 ran 3 test(s), the rows meaningful in it (EX-2); R11 did not rebuild with its own test tree written "
            + "back, so it ran no selection for it and those rows read INFRA in it (EX-6)",
    ])
    func own(_ line: String) {
        #expect(RoutineDisclosures.among([line]).isEmpty)
    }

    @Test("What the code sees of the environment is ordinary, unless a variable was passed or withheld")
    func environment() {
        let plain = SwiftBuildEnvironment.disclosures(requested: [], inherited: [:])
        #expect(RoutineDisclosures.among(plain) == Set(plain))
        let passed = SwiftBuildEnvironment.disclosures(requested: ["TOKEN"], inherited: ["TOKEN": "x"])
        #expect(RoutineDisclosures.among(passed).isEmpty)
        let withheld = SwiftBuildEnvironment.disclosures(requested: [], inherited: ["HTTP_PROXY": "http://a@b"])
        #expect(withheld.count == 2)
        #expect(RoutineDisclosures.among(withheld) == Set(plain))
    }
}
