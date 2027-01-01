import TDReviewCore
import Testing

@Suite("Local mode warns that both commits' code runs with the user's access (NFR-9)")
struct LocalRunWarningTests {
    @Test("The warning names both commits, what their code can reach, and uses no bill-of-health wording (FI-9)")
    func text() {
        let selection = RevisionSelection(
            base: String(repeating: "a", count: 40), baseSelection: "given: main",
            head: String(repeating: "b", count: 40), headSelection: "HEAD"
        )
        let text = LocalRunWarning.text(selection)
        #expect(text.hasPrefix("warning: td-review pr builds and runs the code of both commits "))
        #expect(text.contains("(base aaaaaaaaaaaa, head bbbbbbbbbbbb)"))
        #expect(text.contains("without a sandbox"))
        #expect(text.contains("read and change your files and use your network access"))
        #expect(!text.contains("\n"))
        #expect(DenyList.violations(in: text).isEmpty)
    }
}
