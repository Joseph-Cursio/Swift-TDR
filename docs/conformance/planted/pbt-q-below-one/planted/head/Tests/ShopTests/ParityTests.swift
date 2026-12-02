import Foundation
import PropertyBased
import Shop
import Testing

@Test func flipsParity() async {
    await propertyCheck(count: 1, input: Gen.always(ScriptedDraws.next(cycling: [1, 0]))) { n in
        #expect(Parity.flip(n) % 2 != n % 2)
    }
}

/// Stands in for a generator over 0...1: one draw per test process, taken in turn from `draws`,
/// so the sequence of draws is the same on every run of this fixture (its flake is scripted).
/// The count of draws so far is kept in a file at the package root.
enum ScriptedDraws {
    static func next(cycling draws: [Int], filePath: String = #filePath) -> Int {
        let root = URL(fileURLWithPath: filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let counter = root.appendingPathComponent(".scripted-draws")
        let taken = (try? String(contentsOf: counter, encoding: .utf8)).flatMap { Int($0) } ?? 0
        try? String(taken + 1).write(to: counter, atomically: true, encoding: .utf8)
        return draws[taken % draws.count]
    }
}
