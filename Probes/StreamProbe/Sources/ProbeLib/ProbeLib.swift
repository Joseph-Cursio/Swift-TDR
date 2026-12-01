/// Production code the probes exercise.
public enum ProbeLib {
    public struct ProbeError: Error, Equatable {
        public init() {}
    }

    public static func double(_ value: Int) -> Int { value * 2 }

    public static func failing() throws -> Int { throw ProbeError() }

    public static func trap() -> Never { fatalError("probe trap") }
}
