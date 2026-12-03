/// E101: the rerun-process budget as EX-9's warnings name it: the configured limit, and what an EX-2
/// batch had left of it when its attribution began.
struct RerunBudget: Equatable {
    /// ``ArmSettings/rerunProcessLimit`` (at least 2).
    var limit: Int
    /// The processes left when the batch began; the limit for the first batch and a one-batch run.
    var leftAtStart: Int

    init(limit: Int, leftAtStart: Int? = nil) {
        self.limit = limit
        self.leftAtStart = leftAtStart ?? limit
    }

    /// Earlier batches of the run spent some of the budget.
    var reduced: Bool { leftAtStart < limit }

    /// `limit 100 rerun processes`, or `limit 100 rerun processes, 3 left for this batch`.
    var phrase: String {
        reduced
            ? "limit \(limit) rerun processes, \(leftAtStart) left for this batch"
            : "limit \(limit) rerun processes"
    }
}
