import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-1's note, §12.10: swift-property-based 1.0.0–2.0.1 drops a throw in a property body.
@Suite("swift-property-based pin and its disclosure (SW-1, §12.10)")
struct PropertyBasedPinTests {
    private static let toolchain = "Apple Swift version 6.4.1 (swiftlang-6.4.1.0.1 clang-1700.0.0.1)"

    private static func version(_ version: String) -> PropertyBasedPin {
        PropertyBasedPin(version: version, branch: nil, revision: "cf7151e0123456789")
    }

    @Test("SW-1: the affected range is 1.0.0 through 2.0.1", arguments: [
        ("0.9.0", false), ("1.0.0", true), ("1.4", true), ("2.0.1", true), ("2.0.2", false), ("3.0.0", false),
        ("2.0.1-beta.1", true), ("not.a.version", true),
    ])
    func affectedRange(version: String, affected: Bool) {
        #expect(Self.version(version).isAffected == affected)
    }

    @Test("SW-1: a branch or bare revision pin counts as affected")
    func unversionedPins() {
        let branch = PropertyBasedPin(version: nil, branch: "main", revision: "cf7151e0123456789")
        #expect(branch.isAffected)
        #expect(branch.displayText == "branch main (cf7151e)")
        let revision = PropertyBasedPin(version: nil, branch: nil, revision: "cf7151e0123456789")
        #expect(revision.isAffected)
        #expect(revision.displayText == "revision cf7151e")
    }

    @Test("Package.resolved formats 1, 2 and 3 are read; other packages are not matched")
    func readsResolvedFiles() {
        let version2 = Data("""
        {"pins": [
          {"identity": "swift-numerics", "kind": "remoteSourceControl",
           "location": "https://github.com/apple/swift-numerics", "state": {"revision": "aa", "version": "1.0.2"}},
          {"identity": "swift-property-based", "kind": "remoteSourceControl",
           "location": "https://github.com/x-sheep/swift-property-based",
           "state": {"revision": "bb", "version": "2.0.1"}}
        ], "version": 3}
        """.utf8)
        #expect(PropertyBasedPin.read(resolvedFile: version2)
            == PropertyBasedPin(version: "2.0.1", branch: nil, revision: "bb"))

        let version1 = Data("""
        {"object": {"pins": [
          {"package": "PropertyBased", "repositoryURL": "https://github.com/x-sheep/swift-property-based.git",
           "state": {"branch": "main", "revision": "cf7151e0123456789", "version": null}}
        ]}, "version": 1}
        """.utf8)
        #expect(PropertyBasedPin.read(resolvedFile: version1)
            == PropertyBasedPin(version: nil, branch: "main", revision: "cf7151e0123456789"))

        let unrelated = Data("""
        {"pins": [{"identity": "swift-property-based-extras", "state": {"version": "1.0.0"}}], "version": 2}
        """.utf8)
        #expect(PropertyBasedPin.read(resolvedFile: unrelated) == nil)
        #expect(PropertyBasedPin.read(resolvedFile: Data("not json".utf8)) == nil)
    }

    @Test("§12.10: a randomised row plus an affected pin shows the line; otherwise it is omitted")
    func disclosure() throws {
        let affected = Self.version("2.0.1")
        let line = try #require(PropertyBasedPin.disclosure(
            pins: [.head: affected, .base: affected], anyRandomised: true, toolchain: Self.toolchain
        ))
        #expect(line == "swift-property-based 2.0.1 (base and head): an error thrown inside a propertyCheck body "
            + "is dropped (1.0.0–2.0.1 on Swift 6.2+), so a randomised row can read PASS; only a recorded "
            + "failure counts (SW-1, §12.10)")
        #expect(DenyList.violations(in: line).isEmpty)

        let branch = PropertyBasedPin(version: nil, branch: "main", revision: "abcdef12")
        let mixed = PropertyBasedPin.disclosure(
            pins: [.base: Self.version("1.5.0"), .head: branch],
            anyRandomised: true, toolchain: Self.toolchain
        )
        #expect(mixed?.hasPrefix("swift-property-based 1.5.0 (base), branch main (abcdef1) (head): ") == true)
        #expect(mixed.map { DenyList.violations(in: $0).isEmpty } == true)

        let headOnly = PropertyBasedPin.disclosure(
            pins: [.base: Self.version("2.0.2"), .head: affected], anyRandomised: true, toolchain: Self.toolchain
        )
        #expect(headOnly?.hasPrefix("swift-property-based 2.0.1 (head): ") == true)

        #expect(PropertyBasedPin.disclosure(
            pins: [.base: Self.version("2.0.2"), .head: Self.version("0.9.0")],
            anyRandomised: true, toolchain: Self.toolchain
        ) == nil)
        #expect(PropertyBasedPin.disclosure(pins: [.base: affected], anyRandomised: false, toolchain: Self.toolchain)
            == nil)
        #expect(PropertyBasedPin.disclosure(pins: [:], anyRandomised: true, toolchain: Self.toolchain) == nil)
    }

    @Test("SW-1: the defect needs Swift 6.2 or later; an unreadable version line counts as affected", arguments: [
        ("Apple Swift version 6.1.2 (swiftlang-6.1.2)", false),
        ("Apple Swift version 6.2 (swiftlang-6.2)", true),
        ("Swift version 6.4-dev (LLVM abc)", true),
        ("something else", true),
    ])
    func toolchainGate(line: String, affected: Bool) {
        #expect(PropertyBasedPin.isAffectedToolchain(line) == affected)
        let pins: [Revision: PropertyBasedPin] = [.base: Self.version("1.0.0")]
        #expect((PropertyBasedPin.disclosure(pins: pins, anyRandomised: true, toolchain: line) != nil) == affected)
    }
}
