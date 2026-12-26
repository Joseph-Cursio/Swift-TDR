/// E101: the rerun-process budget as EX-9's warnings name it: the configured limit, and what an EX-2
/// batch had left of it when its attribution began.
struct RerunBudget: Equatable {
    /// ``ArmSettings/rerunProcessLimit`` (at least 2).
    var limit: Int
    /// The processes left when the batch began; the limit for the first batch and a one-batch run.
    var leftAtStart: Int
    /// E121: overtime processes run beyond the limit.
    var overtime = 0

    init(limit: Int, leftAtStart: Int? = nil, overtime: Int = 0) {
        self.limit = limit
        self.overtime = overtime
        self.leftAtStart = leftAtStart ?? limit
    }

    /// Earlier batches of the run spent some of the budget.
    var reduced: Bool { leftAtStart < limit }

    /// `limit 100 rerun processes`, with `, 3 left for this batch` and `, and 12 more after a run that was
    /// stopped or wrote no results` when they apply.
    var phrase: String {
        "limit \(limit) rerun processes"
            + (reduced ? ", \(leftAtStart) left for this batch" : "")
            + (overtime > 0 ? ", and \(overtime) more after a run that was stopped or wrote no results" : "")
    }
}
