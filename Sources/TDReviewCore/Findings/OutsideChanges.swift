/// E137: the pull request's changed files outside the package that the report is about. The package may use them, so
/// what the report says of the whole pull request holds for the package alone when there are any.
struct OutsideChanges {
    /// How many files a line names.
    static let cap = 3

    /// Relative to the repository root.
    let paths: [String]

    init(_ paths: [String]) {
        self.paths = paths
    }

    /// The warning on them, naming the first ``cap`` or, without `whereListed`, all of them; `nil` when there are none.
    func warning(whereListed: String? = nil) -> String? {
        guard !paths.isEmpty else {
            return nil
        }
        let files = paths.count == 1 ? "1 changed file is" : "\(paths.count) changed files are"
        return "\(files) outside this package, whose tests may run \(paths.count == 1 ? "it" : "them"); "
            + "only the package's own are judged (IN-6): " + named(whereListed: whereListed)
    }

    /// The line under WHERE TO LOOK, where nothing else would point at them. `name` spells a path (NFR-14).
    func line(name: (String) -> String) -> String? {
        paths.isEmpty ? nil : "changed outside this package: " + named(whereListed: "", name: name)
    }

    /// `finding`, a statement on the whole pull request, as one on this package.
    func limited(_ finding: RunFinding) -> RunFinding {
        guard !paths.isEmpty else {
            return finding
        }
        var limited = finding
        switch finding.rule {
        case .c02:
            limited.title = "Only tests changed in this package, yet outcomes moved"
            limited.whyFlagged = "No production diff in this package, yet a test outcome moved"
            limited.whyBenign += ", or a change outside this package that its tests run"

        case .c03:
            limited.title = "Only tests changed in this package"
            limited.whyFlagged = "No production diff in this package"

        default:
            limited.whyBenign += ", or a change outside this package that its tests run"
        }
        let note = "\(paths.count) file\(paths.count == 1 ? "" : "s") outside this package changed too"
        limited.evidence = finding.evidence.map { "\($0); \(note)" } ?? note
        return limited
    }

    private func named(whereListed: String?, name: (String) -> String = \.self) -> String {
        guard let whereListed, paths.count > Self.cap else {
            return paths.map(name).joined(separator: ", ")
        }
        let place = whereListed.isEmpty ? "" : ", \(whereListed)"
        return paths.prefix(Self.cap).map(name).joined(separator: ", ")
            + ", … (\(paths.count - Self.cap) more\(place))"
    }
}
