import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// IN-2: each arm's key is a synthetic tree hash over its production revision's production paths,
/// its test revision's test paths, the EX-10 fingerprint and the tool version. Read from real
/// commits; no arm runs.
@Suite("IN-2: arm keys are synthetic tree hashes, not commit SHAs")
struct ArmKeyTests {
    static let manifest = """
        let package = Package(name: "P", targets: [
            .target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"]),
        ])
        """

    static let fingerprint = EnvironmentFingerprint([
        "os": "macOS 27.3", "toolchain": "Swift 6.4", "locale": "LC_ALL=en_US_POSIX", "channels": "stream",
    ])

    static let tool = "td-review 0.1.0 · profile swift 0.1.0-dev"

    /// The four arms' keys between `base` and `head`, keyed as the pipeline keys them.
    static func keys(_ fixture: PackageRepositoryFixture, _ base: String, _ head: String) throws -> [Arm: ArmKey] {
        let analysis = try SwiftClassification.analyze(
            repository: fixture.repository, base: base, head: head, packagePrefix: ""
        )
        var keys: [Arm: ArmKey] = [:]
        for arm in Arm.allCases {
            let result = ArmResult(arm: arm, status: .ran, fingerprint: fingerprint)
            let key: ArmKey = try #require(SwiftMatrixPipeline.keyed(result, analysis: analysis, tool: tool).key)
            keys[arm] = key
        }
        return keys
    }

    /// A base commit, then a feature branch with a production commit and a test commit.
    static func feature(_ fixture: PackageRepositoryFixture) throws -> (base: String, head: String) {
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1\n")
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func one() {}\n")
        try fixture.write("README.md", "P\n")
        let base = try fixture.commit("base")
        try fixture.git("checkout", "--quiet", "-b", "feature")
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 2\n")
        try fixture.commit("production")
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func two() {}\n")
        let head = try fixture.commit("tests")
        return (base, head)
    }

    @Test("A reword and a reorder that reach the same trees give identical keys for every arm")
    func rewordAndReorder() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.feature(fixture)
        let original = try Self.keys(fixture, base, head)

        try fixture.git("commit", "--quiet", "--amend", "-m", "tests, reworded")
        let reworded = try fixture.git("rev-parse", "HEAD")
        #expect(reworded != head)
        #expect(try Self.keys(fixture, base, reworded) == original)

        // The same two changes, committed in the other order.
        try fixture.git("checkout", "--quiet", "-b", "reordered", base)
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func two() {}\n")
        try fixture.commit("tests first")
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 2\n")
        let reordered = try fixture.commit("production second")
        #expect(reordered != head)
        #expect(try Self.keys(fixture, base, reordered) == original)
    }

    @Test("A rebase onto a main with a new production commit changes R00's and R01's production key, not the tests'")
    func rebaseOntoAdvancedMain() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.feature(fixture)
        let before = try Self.keys(fixture, base, head)

        try fixture.git("checkout", "--quiet", "main")
        try fixture.write("Sources/Lib/Other.swift", "public let other = 3\n")
        let advanced = try fixture.commit("main moves on")
        try fixture.git("checkout", "--quiet", "feature")
        try fixture.git("rebase", "--quiet", "main")
        let rebased = try fixture.git("rev-parse", "HEAD")
        let after = try Self.keys(fixture, advanced, rebased)

        for arm in [Arm.r00, .r01] {
            #expect(after[arm]?.production != before[arm]?.production, "\(arm)")
            #expect(after[arm]?.key != before[arm]?.key, "\(arm)")
        }
        for arm in Arm.allCases {
            #expect(after[arm]?.test == before[arm]?.test, "\(arm)")
        }
    }

    @Test("CM-18: with the test tree unchanged, R01's key is R00's and R10's is R11's")
    func unchangedTestTree() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 1\n")
        try fixture.write("Tests/LibTests/LibTests.swift", "import Testing\n@Test func one() {}\n")
        let base = try fixture.commit("base")
        try fixture.write("Sources/Lib/Lib.swift", "public let one = 2\n")
        let head = try fixture.commit("production only")

        let keys = try Self.keys(fixture, base, head)
        #expect(keys[.r01] == keys[.r00])
        #expect(keys[.r10] == keys[.r11])
        #expect(keys[.r00]?.key != keys[.r11]?.key)
    }

    @Test("The partitions follow IN-6: the manifest and unclassified files key production; resources key tests")
    func partitionsFollowPathClasses() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.feature(fixture)
        let start = try Self.keys(fixture, base, head)[.r11]

        try fixture.write("README.md", "P, documented\n")
        let readme = try fixture.commit("readme")
        let afterReadme = try Self.keys(fixture, base, readme)[.r11]
        #expect(afterReadme?.production != start?.production)
        #expect(afterReadme?.test == start?.test)

        try fixture.write("Tests/LibTests/Fixtures/data.json", "{}\n")
        let resource = try fixture.commit("resource")
        let afterResource = try Self.keys(fixture, readme, resource)[.r11]
        #expect(afterResource?.production == afterReadme?.production)
        #expect(afterResource?.test != afterReadme?.test)
    }

    @Test("A commit that only moves a submodule pointer changes the production key (E68)")
    func submodulePointer() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.feature(fixture)
        let first = String(repeating: "1", count: 40)
        let second = String(repeating: "2", count: 40)
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(first),Packages/Vendor")
        let pinned = try fixture.commitIndex("vendor a submodule")
        try fixture.git("update-index", "--cacheinfo", "160000,\(second),Packages/Vendor")
        let moved = try fixture.commitIndex("move the submodule pointer")

        let before = try Self.keys(fixture, base, pinned)
        let after = try Self.keys(fixture, base, moved)
        #expect(try Self.keys(fixture, base, head)[.r11]?.production != before[.r11]?.production)
        for arm in [Arm.r10, .r11] {
            #expect(after[arm]?.production != before[arm]?.production, "\(arm)")
            #expect(after[arm]?.key != before[arm]?.key, "\(arm)")
        }
        for arm in Arm.allCases {
            #expect(after[arm]?.test == before[arm]?.test, "\(arm)")
        }
        // Between the two pointer commits, R00 builds the base pointer and R11 the head's.
        let pointerOnly = try Self.keys(fixture, pinned, moved)
        #expect(pointerOnly[.r00]?.production != pointerOnly[.r11]?.production)
        #expect(pointerOnly[.r00]?.test == pointerOnly[.r11]?.test)
    }

    @Test("A fingerprint field or the tool version changes the key; the channels read do not")
    func fingerprintAndTool() {
        let base = PartitionHashes(blobs: ["Sources/Lib/Lib.swift": "aa", "Tests/LibTests/T.swift": "bb"]) { path in
            path.hasPrefix("Tests/") ? .test : .production
        }
        let key = ArmKey(arm: .r00, base: base, head: base, fingerprint: Self.fingerprint, tool: Self.tool)
        var toolchain = Self.fingerprint.fields.reduce(into: [String: String]()) { $0[$1.name] = $1.value }
        toolchain["toolchain"] = "Swift 6.3"
        var channels = toolchain
        channels["toolchain"] = "Swift 6.4"
        channels["channels"] = "stream; xctest-xunit"

        let otherToolchain = ArmKey(
            arm: .r00, base: base, head: base, fingerprint: EnvironmentFingerprint(toolchain), tool: Self.tool
        )
        let otherChannels = ArmKey(
            arm: .r00, base: base, head: base, fingerprint: EnvironmentFingerprint(channels), tool: Self.tool
        )
        let otherTool = ArmKey(
            arm: .r00, base: base, head: base, fingerprint: Self.fingerprint,
            tool: "td-review 0.2.0 · profile swift 0.1.0"
        )
        #expect(otherToolchain.key != key.key)
        #expect(otherToolchain.production == key.production && otherToolchain.test == key.test)
        #expect(otherChannels.key == key.key)
        #expect(otherTool.key != key.key)
    }

    @Test("A partition hash reads paths and blob SHAs, not dictionary order (NFR-1)")
    func partitionHashIsOrderFree() {
        let pairs = (0..<50).map { ("Sources/Lib/F\($0).swift", String(repeating: "a", count: $0 + 1)) }
        let forward = Dictionary(uniqueKeysWithValues: pairs)
        let backward = Dictionary(uniqueKeysWithValues: pairs.reversed())
        #expect(PartitionHashes.hash(forward) == PartitionHashes.hash(backward))
        var renamed = forward
        renamed["Sources/Lib/G0.swift"] = renamed.removeValue(forKey: "Sources/Lib/F0.swift")
        #expect(PartitionHashes.hash(renamed) != PartitionHashes.hash(forward))
    }
}
