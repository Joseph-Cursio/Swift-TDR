@testable import TDReviewSwiftProfile
import Testing

/// SW-26, E112: the outputs, some perhaps missing, are in the order of xUnit's failures.
@Suite("XCTest's Linux console: whose output it is (SW-26)")
struct CorelibsOwnersTests {
    private static func indices(_ outputs: [CorelibsOwners.Name], _ failures: String...) -> [Int?] {
        CorelibsOwners.indices(of: outputs, in: failures)
    }

    @Test("Namesakes go in order, and an output without a name to the one failure left")
    func order() {
        #expect(Self.indices([.test("A/x"), .test("A/x")], "A/x", "A/x") == [0, 1])
        #expect(Self.indices([.unknown, .test("A/x")], "A/x", "A/x") == [0, 1])
        #expect(Self.indices([.test("A/x"), .suite("A")], "A/x", "A/x") == [0, 1])
        #expect(Self.indices([], "A/x").isEmpty)
    }

    @Test("A missing output leaves only its possible neighbours without an owner")
    func missing() {
        #expect(Self.indices([.test("A/x")], "A/x", "A/x") == [nil])
        #expect(Self.indices([.test("A/x"), .test("B/y")], "A/x", "B/y", "A/x") == [0, 1])
        #expect(Self.indices([.test("B/y"), .test("A/x")], "A/x", "B/y", "A/x") == [1, 2])
        #expect(Self.indices([.unknown, .test("B/y")], "A/x", "C/z", "B/y") == [nil, 2])
        #expect(Self.indices([.suite("C"), .test("B/y")], "A/x", "C/z", "B/y") == [1, 2])
    }

    @Test("Outputs in no possible order: in order within each name whose counts agree")
    func disorder() {
        #expect(Self.indices([.test("B/y"), .test("A/x"), .test("A/x")], "A/x", "A/x", "B/y") == [2, 0, 1])
        #expect(Self.indices([.test("A/x"), .test("A/x"), .test("B/y")], "B/y", "A/x") == [nil, nil, 0])
        #expect(Self.indices([.unknown, .unknown], "A/x") == [nil, nil])
    }
}
