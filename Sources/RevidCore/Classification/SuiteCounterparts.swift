/// D9: the suites one revision's matched tests came from, or went to, at the other revision, so that a renamed,
/// nested or moved suite is compared with its old self. Read from the matched tests alone (D1, D2): tests matched
/// across two suites pair the suites and, innermost first, the types around them.
struct SuiteCounterparts {
    typealias SuiteID = SupportRevision.SuiteID

    /// The suites of one matched test: at this revision and at the other.
    struct Match: Hashable {
        var own: SuiteID
        var other: SuiteID
    }

    private let own: SupportRevision
    private let other: SupportRevision
    private var counterparts: [SuiteID: Set<SuiteID>] = [:]
    /// For every suite that holds a matched test, and each type around it, the modules its tests are in at the
    /// other revision.
    private var modules: [SuiteID: Set<String>] = [:]

    init(matches: Set<Match>, own: SupportRevision, other: SupportRevision) {
        self.own = own
        self.other = other
        for match in matches {
            for suite in SupportRevision.prefixes(of: match.own) {
                modules[suite, default: []].insert(match.other.module)
            }
            var (here, there) = (match.own, match.other)
            while here != there {
                counterparts[here, default: []].insert(there)
                guard !here.path.isEmpty, !there.path.isEmpty else { break }
                here.path.removeLast()
                there.path.removeLast()
            }
        }
    }

    /// Whether a test present at both revisions can reach what `suite`, which the other revision does not have by
    /// this name, declares: it or a type in it holds a matched test, or the other revision has it under the
    /// counterpart of a type around it.
    func isReachable(_ suite: SuiteID) -> Bool {
        if modules[suite] != nil { return true }
        guard let (depth, others) = renamed(around: suite) else { return false }
        return others.contains { counterpart in
            let path = counterpart.path + suite.path.dropFirst(depth)
            return other.suites.contains(SuiteID(module: counterpart.module, path: path))
        }
    }

    /// Whether every counterpart of the renamed suite `item` is declared in holds it, word for word but for the
    /// suite's own name, and together they hold it as often. Every one, since a test from a suite with another
    /// version of the helper did see a change.
    ///
    /// Only for a test suite the other revision does not have by this name, and the types declared in one. Any other
    /// type that holds no tests always counts (D9): under another name or at another place, the tests that used it
    /// can reach another declaration.
    func isCopied(_ item: SupportAnalysis.ItemSignature) -> Bool {
        let suite = SuiteID(module: item.module, path: item.suitePath)
        guard isInTestSuite(suite), let (depth, others) = renamed(around: suite) else { return false }
        let around = suite.path.prefix(depth)
        let counts = others.map { counterpart in
            var copy = item
            copy.module = counterpart.module
            copy.suitePath = counterpart.path + suite.path.dropFirst(depth)
            copy.text = Self.renaming(item.text, from: around.reversed(), to: counterpart.path.reversed())
            return other.count(of: copy)
        }
        return !counts.contains(0) && counts.reduce(0, +) >= own.count(of: item)
    }

    /// The modules of the tests at the other revision that could reach `item`, declared in a suite or type that
    /// revision does not have by this name; `nil` when it has them all, or no matched test was in one.
    func modules(reaching item: SupportAnalysis.ItemSignature) -> Set<String>? {
        let suite = SuiteID(module: item.module, path: item.suitePath)
        let missing = SupportRevision.prefixes(of: suite).dropFirst().first { !other.suites.contains($0) }
        guard let missing, let found = modules[missing] else { return nil }
        return isInTestSuite(suite) ? found : found.union([item.module])
    }

    /// The modules where the other revision holds `item`, which ``isCopied(_:)`` found in every counterpart.
    func modules(holdingCopyOf item: SupportAnalysis.ItemSignature) -> Set<String> {
        Set((renamed(around: SuiteID(module: item.module, path: item.suitePath))?.others ?? []).map(\.module))
    }

    /// Whether `suite` is, or is declared in, a test suite the other revision does not have by this name.
    private func isInTestSuite(_ suite: SuiteID) -> Bool {
        SupportRevision.prefixes(of: suite).contains { own.testSuites.contains($0) && !other.suites.contains($0) }
    }

    /// The depth and counterparts of the innermost type of `suite`'s path that has any.
    private func renamed(around suite: SuiteID) -> (depth: Int, others: Set<SuiteID>)? {
        for around in SupportRevision.prefixes(of: suite).dropFirst().reversed() {
            if let others = counterparts[around] {
                return (around.path.count, others)
            }
        }
        return nil
    }

    /// `text` with each name of `own` replaced by the one at its place in `other` where ``ItemTextScanner`` is sure
    /// that it is code, and not as a member (`. Name`), which may be another declaration's.
    private static func renaming(_ text: String, from own: [String], to other: [String]) -> String {
        let changed = zip(own, other).filter { $0 != $1 }
        guard !changed.isEmpty else { return text }
        let names = Dictionary(changed) { first, _ in first }
        var (previous, scanner) = ("", ItemTextScanner())
        let tokens = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        let renamed = tokens.map { token in
            defer { previous = token }
            return scanner.isCode(token) && previous != "." ? names[token] ?? token : token
        }
        return renamed.joined(separator: " ")
    }
}
