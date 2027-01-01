import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12: a closure parameter carries the call its closure is passed to, and the
/// best-effort refactors (a local inside an assertion's closure, a negated comparison local, a
/// recursive nested function). Defects 1 and 8 of the third pairing verifier.
@Suite("Local binding pairing: closure parameters and best-effort refactors (D12)")
struct LocalBindingClosureParameterTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    private static func expectChanged(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation),
            .changed,
            sourceLocation: sourceLocation
        )
    }

    private static func expectStructural(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(try BodyFixture.compare(base, head, sourceLocation: sourceLocation) == structural,
                sourceLocation: sourceLocation)
    }

    @Test("Defect 1: a forEach parameter carries its receiver, so another collection is changed")
    func forEachReceiver() throws {
        try Self.expectChanged(
            "items.forEach { item in #expect(item.isValid) }",
            "others.forEach { x in #expect(x.isValid) }"
        )
        try Self.expectChanged(
            "items.forEach { item in #expect(item.isValid) }",
            "items.dropFirst().forEach { item in #expect(item.isValid) }"
        )
        try Self.expectChanged(
            "cases.forEach { #expect(validate($0)) }",
            "cases.filter { $0.isSimple }.forEach { #expect(validate($0)) }"
        )
        try Self.expectChanged("items.forEach { #expect($0.isValid) }", "[Item]().forEach { #expect($0.isValid) }")
        try Self.expectChanged(
            "zip(inputs, outputs).forEach { #expect(f($0) == $1) }",
            "zip(inputs, inputs).forEach { #expect(f($0) == $1) }"
        )
        // Other calls carry their name too.
        try Self.expectChanged(
            "items.map { item in #expect(item.isValid) }",
            "others.map { x in #expect(x.isValid) }"
        )
        // Renaming the parameter, or naming `$0`, is no change.
        try Self.expectStructural(
            "items.forEach { item in #expect(item.isValid) }",
            "items.forEach { #expect($0.isValid) }"
        )
    }

    @Test("Defect 8: forEach and for-in over one sequence compare equal")
    func forEachEqualsForIn() throws {
        try Self.expectStructural(
            "items.forEach { item in #expect(item.isValid) }",
            "for item in items { #expect(item.isValid) }"
        )
        try Self.expectStructural(
            "zip(inputs, outputs).forEach { #expect(f($0) == $1) }",
            "for (input, output) in zip(inputs, outputs) { #expect(f(input) == output) }"
        )
        try Self.expectChanged(
            "items.forEach { item in #expect(item.isValid) }",
            "for item in others { #expect(item.isValid) }"
        )
    }

    @Test("Defect 8: a local extracted inside an assertion's closure is structural")
    func localInsideAssertionClosure() throws {
        try Self.expectStructural(
            "#expect(xs.allSatisfy { x in x * 2 > 0 })",
            "#expect(xs.allSatisfy { x in let y = x * 2; return y > 0 })"
        )
        try Self.expectStructural(
            "#expect(xs.allSatisfy { x in x.value.isValid })",
            "#expect(xs.allSatisfy { x in let v = x.value\nreturn v.isValid })"
        )
        // Precedence is kept: the extracted sum is not the same as the unparenthesised text.
        try Self.expectChanged(
            "#expect(xs.allSatisfy { x in x + 1 * 2 > 0 })",
            "#expect(xs.allSatisfy { x in let y = x + 1; return y * 2 > 0 })"
        )
        try Self.expectChanged(
            "#expect(items.allSatisfy { item in let v = item.value; let u = item.other; return v.ok })",
            "#expect(items.allSatisfy { item in let v = item.value; let u = item.other; return u.ok })"
        )
    }

    @Test("Defect 8: a negated comparison local inlined is structural")
    func negatedComparisonLocal() throws {
        try Self.expectStructural("let same = a == b\n#expect(!same)", "#expect(!(a == b))")
        try Self.expectChanged("let same = a == b\n#expect(!same)", "#expect(!(a != b))")
    }

    @Test("Defect 8: renaming a recursive nested function is structural")
    func recursiveNestedFunction() throws {
        try Self.expectStructural(
            "func fact(_ n: Int) -> Int { n <= 1 ? 1 : n * fact(n - 1) }\n#expect(fact(x) == y)",
            "func factorial(_ n: Int) -> Int { n <= 1 ? 1 : n * factorial(n - 1) }\n#expect(factorial(x) == y)"
        )
        // Calling another function of the old name is not recursion.
        try Self.expectChanged(
            "func fact(_ n: Int) -> Int { n <= 1 ? 1 : n * fact(n - 1) }\n#expect(fact(x) == y)",
            "func factorial(_ n: Int) -> Int { n <= 1 ? 1 : n * fact(n - 1) }\n#expect(factorial(x) == y)"
        )
    }
}
