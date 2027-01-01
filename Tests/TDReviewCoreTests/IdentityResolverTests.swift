import TDReviewCore
import Testing

@Suite("Test identity collisions (ID-3)")
struct IdentityResolverTests {
    private func entry(_ name: String, file: String, line: Int = 1) -> InventoryEntry {
        InventoryEntry(
            key: TestKey(module: "LedgerTests", suitePath: [], name: name),
            file: file,
            span: LineSpan(start: line, end: line + 2),
            framework: "swift-testing",
            bodyHash: "hash-\(file)-\(name)"
        )
    }

    @Test("Two same-named tests in two files give two rows, both flagged")
    func collisionAcrossFiles() {
        let resolved = IdentityResolver.resolveCollisions([
            entry("rounds()", file: "Tests/LedgerTests/A.swift"),
            entry("rounds()", file: "Tests/LedgerTests/B.swift"),
        ])

        #expect(resolved.count == 2)
        #expect(resolved.allSatisfy { $0.flags.contains(.locationDependent) })
        #expect(Set(resolved.map(\.key)).count == 2)
        #expect(resolved.map(\.key.tieBreakerFile) == ["Tests/LedgerTests/A.swift", "Tests/LedgerTests/B.swift"])
        #expect(IdentityResolver.unresolvedCollisions(in: resolved).isEmpty)
    }

    @Test("Keys that do not collide get no tie-breaker")
    func noCollision() {
        let resolved = IdentityResolver.resolveCollisions([
            entry("rounds()", file: "A.swift"),
            entry("formats()", file: "A.swift"),
        ])
        #expect(resolved.allSatisfy { $0.key.tieBreakerFile == nil && $0.flags.isEmpty })
    }

    @Test("A collision inside one file is reported, never merged")
    func sameFileCollisionIsReported() {
        let resolved = IdentityResolver.resolveCollisions([
            entry("check(_:)", file: "A.swift", line: 1),
            entry("check(_:)", file: "A.swift", line: 10),
        ])
        #expect(resolved.count == 2)
        #expect(IdentityResolver.unresolvedCollisions(in: resolved).count == 1)
    }
}
