public extension PRReportDocument {
    /// C4: the production modules a test module reaches.
    struct ModuleReachEntry: Hashable, Sendable, Encodable {
        public var module: String
        public var reaches: [String]
    }
}
