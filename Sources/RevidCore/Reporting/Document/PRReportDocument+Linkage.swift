public extension PRReportDocument {
    /// WL-1's linkage as it ran.
    struct LinkageEntry: Hashable, Sendable, Encodable {
        /// `built` or `not-built`.
        public var state: String
        /// Why it did not run.
        public var reason: String?
        public var disclosures: [String]
        /// Sorted by module; absent under the convention fallback (no module filter, no C4).
        public var moduleReach: [ModuleReachEntry]?

        init(_ linkage: LinkageReport) {
            switch linkage.state {
            case .built:
                state = "built"

            case .notBuilt(let why):
                state = "not-built"
                reason = why
            }
            disclosures = linkage.disclosures
            moduleReach = linkage.moduleReach.map { reach in
                reach.reach.keys.sorted().map { module in
                    ModuleReachEntry(module: module, reaches: (reach.reach[module] ?? []).sorted())
                }
            }
        }
    }
}
