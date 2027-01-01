public extension PRReportDocument {
    /// EX-5's protocol as run, with RP-1's detection power.
    struct Repetition: Hashable, Sendable, Encodable {
        /// How many times a cell that differs between old and new code runs.
        public var runs: Int
        /// How many times a hybrid cell beside a red cell runs.
        public var hybridRuns: Int
        public var repeatedRows: Int
        /// Each repetition runs alone in a fresh process (EX-5).
        public var freshProcess: Bool
        /// RP-1: what the protocol can detect, e.g. "a test failing 10% of runs passes 3/3 about
        /// 73% of the time".
        public var detectionPower: String

        init(_ repetition: RepetitionProtocol) {
            runs = repetition.runs
            hybridRuns = repetition.hybridRuns
            repeatedRows = repetition.repeatedRows
            freshProcess = true
            detectionPower = repetition.detectionPower
        }
    }
}
