import TDReviewCore

/// Parses the test IDs the Swift Testing runner emits on its event stream (SW-5).
///
/// The runner's form is `Module.Suite.Nested/function(labels:)/File.swift:line:col`.
/// The trailing source location is stripped, because adding a line above a
/// test changes the runner's ID and would change the key (ID-2).
public enum RunnerTestID {
    /// The key for a runner ID, or `nil` if it has no module and function component.
    public static func key(from runnerID: String) -> TestKey? {
        var components = split(runnerID, on: "/")
        if let last = components.last, isSourceLocation(last) {
            components.removeLast()
        }
        if components.count == 1, let free = freeFunction(components[0]) {
            return free
        }
        guard components.count >= 2, let name = components.last, !name.isEmpty else {
            return nil
        }
        // Everything before the function is the type path, dot-separated, module first.
        let typePath = components.dropLast().flatMap { split($0, on: ".") }
        guard let module = typePath.first, !module.isEmpty else {
            return nil
        }
        return TestKey(module: module, suitePath: Array(typePath.dropFirst()), name: name)
    }

    /// A free test function: the runner joins its module and name with a dot,
    /// `Module.name()` (verified on Swift 6.4 by the M0 probe). Module names hold no dots.
    private static func freeFunction(_ component: String) -> TestKey? {
        guard let dot = component.firstIndex(of: "."), component[..<dot].first != "`",
              !component[..<dot].isEmpty, !component[..<dot].contains("("),
              component.hasSuffix(")") else {
            return nil
        }
        let name = String(component[component.index(after: dot)...])
        return TestKey(module: String(component[..<dot]), suitePath: [], name: name)
    }

    /// `text` split at `separator`, except inside a backtick-quoted raw identifier such as
    /// `` `reads v1.2`() `` or `` `Parser.Tests` `` (SW-5); the backticks are kept, as the
    /// inventory keeps them. Empty pieces are kept.
    static func split(_ text: String, on separator: Character) -> [String] {
        var pieces: [String] = []
        var current = ""
        var quoted = false
        for character in text {
            if character == "`" {
                quoted.toggle()
            }
            if character == separator, !quoted {
                pieces.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        pieces.append(current)
        return pieces
    }

    /// `File.swift:12:5`
    static func isSourceLocation(_ component: String) -> Bool {
        let parts = component.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].hasSuffix(".swift") else { return false }
        return parts[1].allSatisfy(\.isNumber) && !parts[1].isEmpty
            && parts[2].allSatisfy(\.isNumber) && !parts[2].isEmpty
    }
}
