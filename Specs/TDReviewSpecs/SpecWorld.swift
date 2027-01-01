/// What one scenario has set up and found, one part for each kind of feature. Each scenario gets its
/// own, and nothing in it is shared, so scenarios run in parallel.
final class SpecWorld {
    /// Features/rules: one test's row of cells, and its findings.
    var row = RowWorld()
    /// Features/rules/whole_run and known_flaky: every test of a run, and what is found about each and the run.
    var run = RunWorld()
    /// Features/config: a `.td-review.yml`, the command line, and what they resolve to.
    var config = ConfigWorld()
    /// Features/classification: test files at base and at head, and each test's change class.
    var tests = ClassificationWorld()
    /// Features/report and Features/command: the files of a pull request, and the results its tests give.
    var pullRequest = PullRequestFiles()
    var results = GivenResults()
    /// Features/report: the pull request judged, and what TD-Review writes about it.
    var review = ReviewWorld()
    /// Features/report/timing: how long a run took.
    var timing = TimingWorld()
    /// Features/command: the built command, and what it left.
    var command = CommandWorld()

    /// The run the scenario judged: the one of its pull request's files if it has them.
    var judged: any JudgedRun { review.isJudged ? review : run }
}
