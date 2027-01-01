import TDReviewCore

/// Collects ``UnreadRecords`` from an event stream's lines of other versions (E124). It uses the version, the kinds and
/// the module that starts a listed test's ID, none of them an underscored field (SW-2).
struct UnreadRecordScan {
    private var versions: Set<String> = []
    private var modules: Set<String> = []
    /// A record whose shape is another, so it may list tests unseen.
    private var hasUnknownShape = false
    /// The process being read has listed a test or started its run, and has not ended it.
    private var isOpen = false
    private var hasStarted = false
    private var endedEarly = false
    /// The first such line, from 1.
    private(set) var firstLine = 0

    /// - Parameter record: `nil` when only its version could be read.
    mutating func add(version: String, record: StreamRecord?, line: Int) {
        if versions.isEmpty { firstLine = line }
        versions.insert(version)
        guard let record else {
            hasUnknownShape = true
            return
        }
        switch (record.kind, record.payload.kind) {
        case ("test", _), (_, "runStarted"):
            // A process lists its tests, starts its run and ends it (E5).
            endedEarly = endedEarly || hasStarted
            isOpen = true
            hasStarted = record.payload.kind == "runStarted"
            if record.kind == "test", let id = record.payload.id {
                modules.insert(String(id.prefix { $0 != "." }))
            }

        case (_, "runEnded"):
            (isOpen, hasStarted) = (false, false)

        default:
            break
        }
    }

    /// `nil` when there was no such line. `names` gives the modules their targets' names (E119).
    func records(names: TestModuleNames) -> UnreadRecords? {
        guard !versions.isEmpty else {
            return nil
        }
        let targets = Set(modules.map { names.key(TestKey(module: $0, suitePath: [], name: "")).module })
        return UnreadRecords(
            versions: Array(versions), modules: hasUnknownShape ? nil : Array(targets), endedEarly: endedEarly || isOpen
        )
    }
}
