import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// NO-3, E8: what counts as setup code.
@Suite("Setup spans: initializers and XCTest setUp overrides (NO-3)")
struct SetupSpanFinderTests {
    @Test("Initializers and setUp / setUpWithError count; tearDown, setUp(with:) and other methods do not")
    func spans() {
        let source = """
            struct S {
                init() {
                    value = 1
                }
                func helper() {}
            }
            final class C: XCTestCase {
                override func setUpWithError() throws {
                    try super.setUpWithError()
                }
                override func tearDown() {}
                func setUp(with value: Int) {}
                override func setUp() async throws {}
            }
            """
        #expect(SetupSpanFinder.spans(in: source) == [
            LineSpan(start: 2, end: 4), LineSpan(start: 8, end: 10), LineSpan(start: 13, end: 13),
        ])
    }
}
