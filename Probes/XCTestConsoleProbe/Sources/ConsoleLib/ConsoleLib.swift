public enum ConsoleLib {
    public struct LibError: Error {
        public init() {}
    }

    public static func failing() throws -> Int {
        throw LibError()
    }

    public static func trap(_ why: String) -> Never {
        fatalError(why)
    }

    /// Crashes far below the test, so the production frame is deep in the backtrace.
    public static func trap(atDepth depth: Int) -> Int {
        if depth == 0 {
            trap("deep trap")
        }
        return trap(atDepth: depth - 1) + 1
    }
}
