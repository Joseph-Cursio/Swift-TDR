import Foundation

/// How many tests of this suite have started in this test process.
enum Visits {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var count = 0

    static func enter() {
        lock.lock()
        defer { lock.unlock() }
        count += 1
    }

    static var current: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}
