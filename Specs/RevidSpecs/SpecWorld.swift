/// What one scenario has set up and found, one part for each kind of feature. Each scenario gets its
/// own, and nothing in it is shared, so scenarios run in parallel.
final class SpecWorld {
    /// Features/rules: one test's row of cells, and its findings.
    var row = RowWorld()
    /// Features/rules/whole_run and known_flaky: every test of a run, and what is found about each and the run.
    var run = RunWorld()
    /// Features/config: a `.revid.yml`, the command line, and what they resolve to.
    var config = ConfigWorld()
    /// Features/classification: test files at base and at head, and each test's change class.
    var tests = ClassificationWorld()
}
