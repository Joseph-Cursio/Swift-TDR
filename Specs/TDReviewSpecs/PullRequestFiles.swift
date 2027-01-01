import Gherkin
import SwiftParser
import SwiftSyntax
import TDReviewCore

/// The files a scenario gives a pull request: at the base and head commits, on a main that moved on, and in the
/// checkout. Every path is from the repository's root.
struct PullRequestFiles {
    /// What a file of the checkout is to git.
    enum CheckoutState {
        /// The head commit has the file, and its text on disk is another.
        case edited
        /// The same, or a new file, added with `git add`.
        case staged
        /// Git was never told of the file.
        case untracked
    }

    /// One file of the checkout whose text is in no commit.
    struct CheckoutFile {
        var path: String
        var text: String
        var state: CheckoutState
    }

    /// Where the checkout came from.
    enum Origin {
        /// A repository of its own, with no remote.
        case local
        /// A clone with the pull request's last commit and no other, and no main.
        case shallowClone
        /// A clone of a fork whose main is still at the base commit. The branch was made from upstream's main.
        case staleFork
    }

    /// The manifest of a package the scenario gives none: the library Ledger and its tests.
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            products: [.library(name: "Ledger", targets: ["Ledger"])],
            targets: [.target(name: "Ledger"), .testTarget(name: "LedgerTests", dependencies: ["Ledger"])]
        )

        """

    private var texts: [Revision: [String: String]] = [.base: [:], .head: [:]]
    /// The files main has changed since the branch left it.
    private var mainChanges: [String: String] = [:]
    private(set) var checkout: [CheckoutFile] = []
    /// The package's folder; empty when it is the repository's root.
    private(set) var package = ""
    private(set) var origin = Origin.local
    private(set) var mainBranch = "main"

    /// `Given <path> at base is:`. Swift that doesn't parse fails the step, as TD-Review would read a repaired version
    /// of it and not what the scenario shows.
    mutating func write(_ text: String, to path: String, at revision: Revision) throws {
        try expect(texts[revision]?[path] == nil, "The scenario gives \(path) at \(revision.rawValue) twice.")
        try Self.check(text, at: path)
        texts[revision]?[path] = text + "\n"
    }

    /// `Given <path> on main is now:`.
    mutating func writeOnMain(_ text: String, to path: String) throws {
        try expect(mainChanges[path] == nil, "The scenario gives \(path) on main twice.")
        try Self.check(text, at: path)
        mainChanges[path] = text + "\n"
    }

    /// `Given the checkout has an edited, a staged or an untracked <path>:`.
    mutating func leave(_ text: String, at path: String, as state: CheckoutState) throws {
        try expect(!checkout.contains { $0.path == path }, "The scenario gives the checkout's \(path) twice.")
        try Self.check(text, at: path)
        checkout.append(CheckoutFile(path: path, text: text + "\n", state: state))
    }

    mutating func setPackage(_ folder: String) throws {
        try expect(package.isEmpty, "The scenario says twice where the package is.")
        package = ChangedPathDiff.normalisedPrefix(folder)
        try expect(!package.isEmpty, "\"\(folder)\" is the repository's root, not a folder below it.")
    }

    mutating func setOrigin(_ given: Origin) throws {
        try expect(origin == .local, "The scenario says twice where the checkout came from.")
        origin = given
    }

    mutating func setMainBranch(_ name: String) {
        mainBranch = name
    }

    /// Every file of the base commit.
    func base() throws -> [String: String] {
        let base = texts[.base] ?? [:]
        try expect(!base.isEmpty || texts[.head]?.isEmpty == false, "The scenario gives the pull request no file.")
        return withManifest(base)
    }

    /// Every file of main's last commit, or nil when main hasn't moved on.
    func main() throws -> [String: String]? {
        try mainChanges.isEmpty ? nil : base().merging(mainChanges) { _, new in new }
    }

    /// Every file of the pull request's last commit. A branch made from a main that moved on has main's changes too.
    func head() throws -> [String: String] {
        let head = withManifest(texts[.head] ?? [:])
        guard origin == .staleFork else { return head }
        let base = try base()
        guard let main = try main() else {
            throw StepFailure("Say what upstream's main has that the fork doesn't: \"<file> on main is now:\".")
        }
        var merged = main
        for path in Set(head.keys).union(base.keys) where head[path] != base[path] {
            try expect(main[path] == base[path], "Both main and the pull request change \(path): change two files.")
            merged[path] = head[path]
        }
        return merged
    }

    /// The first production file the pull request changes, which a compiler's error is in when it doesn't build.
    func changedProductionFile() throws -> String {
        let (base, head) = (try base(), try head())
        let changed = Set(base.keys).union(head.keys).filter { base[$0] != head[$0] }.sorted()
        let prefix = package.isEmpty ? "" : "\(package)/"
        return changed.first { $0.hasPrefix("\(prefix)Sources/") }.map { String($0.dropFirst(prefix.count)) }
            ?? "Sources/Ledger/Ledger.swift"
    }

    private func withManifest(_ files: [String: String]) -> [String: String] {
        let path = package.isEmpty ? "Package.swift" : "\(package)/Package.swift"
        let isGiven = texts.values.contains { $0[path] != nil }
        return isGiven ? files : files.merging([path: Self.manifest]) { given, _ in given }
    }

    private static func check(_ text: String, at path: String) throws {
        let folders = path.split(separator: "/", omittingEmptySubsequences: false)
        try expect(
            !folders.contains("") && !folders.contains("..") && !folders.contains(".git"),
            "\"\(path)\" is no file of the repository. Write its path from the root: Sources/Ledger/Ledger.swift."
        )
        if path.hasSuffix(".swift") {
            try expect(!Parser.parse(source: text).hasError, "\(path) doesn't parse.")
        }
    }
}
