import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// RP-1: `revid pr` names only what is still not built; CL-8 and CL-7 run in the findings engine.
@Suite("revid pr disclosures (RP-1, CL-7, CL-8)")
struct PRDisclosureTests {
    @Test("The classify not-built line becomes the pr one; other lines are kept")
    func notBuiltForPR() {
        #expect(SwiftMatrixPipeline.prDisclosure(ClassificationDisclosures.notBuilt)
            == ClassificationDisclosures.notBuiltForPR)
        #expect(ClassificationDisclosures.notBuiltForPR == "not built: manual matching (ID-7), commit chaining (ID-8)")
        #expect(!ClassificationDisclosures.notBuiltForPR.contains("CL-8"))
        #expect(!ClassificationDisclosures.notBuiltForPR.contains("CL-7"))
        let other = "manifest: Package.swift (static)"
        #expect(SwiftMatrixPipeline.prDisclosure(other) == other)
    }
}
