import RevidCore

/// Parses the test IDs the Swift Testing runner emits on its event stream (SW-5).
///
/// The runner's form is `Module.Suite.Nested/function(labels:)/File.swift:line:col`.
/// The trailing source location is stripped, because adding a line above a
/// test changes the runner's ID and would change the key (ID-2).
public enum RunnerTestID {
    /// The key for a runner ID, or `nil` if it has no module and function component.
    public static func key(from runnerID: String) -> TestKey? {
        var components = runnerID.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if let last = components.last, isSourceLocation(last) {
            components.removeLast()
        }
        guard components.count >= 2, let name = components.last, !name.isEmpty else {
            return nil
        }
        // Everything before the function is the type path, dot-separated, module first.
        let typePath = components.dropLast().flatMap { $0.split(separator: ".").map(String.init) }
        guard let module = typePath.first, !module.isEmpty else {
            return nil
        }
        return TestKey(module: module, suitePath: Array(typePath.dropFirst()), name: name)
    }

    /// `File.swift:12:5`
    static func isSourceLocation(_ component: String) -> Bool {
        let parts = component.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].hasSuffix(".swift") else { return false }
        return parts[1].allSatisfy(\.isNumber) && !parts[1].isEmpty
            && parts[2].allSatisfy(\.isNumber) && !parts[2].isEmpty
    }
}
