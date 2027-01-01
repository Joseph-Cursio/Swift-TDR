import Foundation

/// `corpus build`.
public extension CorpusOperations {
    /// Builds the draw `request.name` with ``BuildRecorder`` and returns its build record.
    @discardableResult
    static func buildDraw(
        _ request: BuildRequest,
        clones: URL,
        store: CorpusStore,
        identity: ToolIdentity,
        revid: TDReviewRunner,
        machine: MachineReader = MachineReader(),
        git: CorpusGit = CorpusGit()
    ) throws -> BuildDocument {
        let recorder = BuildRecorder(
            store: store, identity: identity, revid: revid, clones: clones, machine: machine, git: git
        )
        return try recorder.build(request)
    }
}
