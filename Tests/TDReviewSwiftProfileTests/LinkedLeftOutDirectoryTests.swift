import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D20: a directory the target excludes, or takes as a resource, is a source of it only by another path. A test can
/// still read the files left out.
@Suite("Links and directories the target leaves out: every changed path is listed, no untouched file is (D20)")
struct LinkedLeftOutDirectoryTests {
    /// One revision: the target's `exclude:` or `resources:` argument, and its links with their targets.
    struct Side: Sendable {
        var argument = ""
        var links: [String: String] = [:]
        /// The number `Sub/A.swift` compares with.
        var limit = 2
    }

    struct Case: CustomTestStringConvertible, Sendable {
        var name: String
        var base: Side
        var head: Side
        var paths: [String]
        var rows: [String]

        var testDescription: String { name }
    }

    static let main = "Tests/T/Main.swift main()"
    static let linked = "Tests/T/Link/A.swift alpha()"
    static let real = "Tests/T/Sub/A.swift alpha()"
    static let second = "Tests/T/Two/B.swift beta()"

    /// The manifest is the same at both revisions, so only the link can mark a test.
    static let linkCommits: [Case] = [
        #"exclude: ["Sub", "Other"]"#, #"resources: [.copy("Sub"), .copy("Other")]"#,
    ].flatMap { argument in
        let plain = Side(argument: argument)
        let link = Side(argument: argument, links: ["Link": "Sub"])
        return [
            Case(
                name: "added, \(argument)", base: plain, head: link,
                paths: ["added Tests/T/Link/A.swift"], rows: ["\(linked) new", "\(main) unchanged"]
            ),
            Case(
                name: "removed, \(argument)", base: link, head: plain,
                paths: ["deleted Tests/T/Link/A.swift"], rows: ["\(linked) dropped", "\(main) unchanged"]
            ),
            Case(
                name: "repointed, \(argument)", base: link, head: Side(argument: argument, links: ["Link": "Other"]),
                paths: ["modified Tests/T/Link/A.swift"],
                rows: ["\(linked) modified-assertive", "\(main) unchanged"]
            ),
            Case(
                name: "added with an edit, \(argument)", base: plain,
                head: Side(argument: argument, links: ["Link": "Sub"], limit: 4),
                paths: ["added Tests/T/Link/A.swift", "modified Tests/T/Sub/A.swift"],
                rows: ["\(linked) new", "\(main) support-affected"]
            ),
            Case(
                name: "removed with an edit, \(argument)", base: link, head: Side(argument: argument, limit: 4),
                paths: ["deleted Tests/T/Link/A.swift", "modified Tests/T/Sub/A.swift"],
                rows: ["\(linked) silenced", "\(main) support-affected"]
            ),
        ]
    }

    /// The link is left out and the directories behind it are compiled: only a test that reads through the link can
    /// tell, so the change marks the target as any resource's does.
    static let leftOutLinkCommits: [Case] = [
        #"exclude: ["Data"]"#, #"resources: [.copy("Data")]"#,
    ].flatMap { argument in
        let plain = Side(argument: argument)
        let link = Side(argument: argument, links: ["Data": "Sub"])
        let marked = ["\(main) support-affected", "\(real) support-affected", "\(second) support-affected"]
        return [
            Case(
                name: "left-out link added, \(argument)", base: plain, head: link,
                paths: ["added Tests/T/Data/A.swift"], rows: marked
            ),
            Case(
                name: "left-out link removed, \(argument)", base: link, head: plain,
                paths: ["deleted Tests/T/Data/A.swift"], rows: marked
            ),
            Case(
                name: "left-out link repointed, \(argument)", base: link,
                head: Side(argument: argument, links: ["Data": "Two"]),
                paths: ["deleted Tests/T/Data/A.swift", "added Tests/T/Data/B.swift"], rows: marked
            ),
            Case(
                name: "left-out link kept, \(argument)", base: link, head: link, paths: [],
                rows: ["\(main) unchanged", "\(real) unchanged", "\(second) unchanged"]
            ),
        ]
    }

    /// The link stays and the file behind it is edited: one path is compiled, the other is a resource.
    static let editCommits: [Case] = [#"exclude: ["Sub"]"#, #"resources: [.copy("Sub")]"#].map { argument in
        Case(
            name: "link kept, file edited, \(argument)", base: Side(argument: argument, links: ["Link": "Sub"]),
            head: Side(argument: argument, links: ["Link": "Sub"], limit: 4),
            paths: ["modified Tests/T/Link/A.swift", "modified Tests/T/Sub/A.swift"],
            rows: ["\(linked) modified-assertive", "\(main) support-affected"]
        )
    }

    static let excluded = #"exclude: ["Sub"]"#
    static let compiled = Side()
    static let both = Side(links: ["Link": "Sub"])
    static let throughLink = Side(argument: excluded, links: ["Link": "Sub"])

    /// The manifest changes, which marks every test (CL-2).
    static let manifestCommits: [Case] = [
        Case(
            name: "exclude and link added", base: compiled, head: throughLink,
            paths: ["modified Package.swift", "added Tests/T/Link/A.swift"],
            rows: ["\(linked) support-affected", "\(main) support-affected"]
        ),
        Case(
            name: "exclude and link removed", base: throughLink, head: compiled,
            paths: ["modified Package.swift", "deleted Tests/T/Link/A.swift"],
            rows: ["\(main) support-affected", "\(real) support-affected"]
        ),
        Case(
            name: "exclude added, the link stays", base: both, head: throughLink,
            paths: ["modified Package.swift"], rows: ["\(linked) support-affected", "\(main) support-affected"]
        ),
        Case(
            name: "exclude removed, the link stays", base: throughLink, head: both,
            paths: ["modified Package.swift"], rows: ["\(linked) support-affected", "\(main) support-affected"]
        ),
        Case(
            name: "the exclude moves from the directory to the link", base: throughLink,
            head: Side(argument: #"exclude: ["Link"]"#, links: ["Link": "Sub"]),
            paths: ["modified Package.swift"], rows: ["\(main) support-affected", "\(real) support-affected"]
        ),
        Case(
            name: "an excluded link is compiled beside a new one",
            base: Side(argument: #"exclude: ["Sub", "Link"]"#, links: ["Link": "Sub"]),
            head: Side(argument: excluded, links: ["Link": "Sub", "ALink": "Sub"]),
            paths: ["modified Package.swift", "added Tests/T/ALink/A.swift"],
            rows: ["Tests/T/ALink/A.swift alpha() new", "\(main) support-affected"]
        ),
    ]

    static func commit(_ side: Side, to fixture: PackageRepositoryFixture) throws -> String {
        let named = #"name: "T", dependencies: ["L"]"#
        try fixture.write("Package.swift", LinkedDirectoryTests.staticManifest.replacingOccurrences(
            of: named, with: side.argument.isEmpty ? named : "\(named), \(side.argument)"
        ))
        try fixture.write("Tests/T/Sub/A.swift", LinkedDirectoryTests.suite("Alpha", limit: side.limit))
        for (link, target) in side.links.sorted(by: { $0.key < $1.key }) {
            try fixture.symlink("Tests/T/\(link)", to: target)
        }
        return try fixture.commit("side")
    }

    @Test("Only what the commit changed is listed, and only that marks a test", arguments:
        linkCommits + leftOutLinkCommits + editCommits + manifestCommits)
    func untouchedFiles(example: Case) throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Tests/T/Main.swift", LinkedDirectoryTests.suite("Main"))
        // The other cases do not leave `Other` out, so there it would be a second suite.
        if example.base.argument.contains("Other") {
            try fixture.write("Tests/T/Other/A.swift", LinkedDirectoryTests.suite("Alpha", limit: 3))
        }
        if example.base.argument.contains("Data") {
            try fixture.write("Tests/T/Two/B.swift", LinkedDirectoryTests.suite("Beta"))
        }
        let base = try Self.commit(example.base, to: fixture)
        for link in example.base.links.keys.sorted() {
            try fixture.delete("Tests/T/\(link)")
        }
        let head = try Self.commit(example.head, to: fixture)
        let analysis = try LinkedDirectoryTests.analyze(fixture, base, head)
        #expect(analysis.result.changedPaths.map { "\($0.change.rawValue) \($0.path)" } == example.paths)
        #expect(LinkedDirectoryTests.rows(analysis) == example.rows)
    }
}
