import TDReviewCore

/// SW-5, E119: a test target's name and the name of the module SwiftPM builds it as.
///
/// Rows, gates, repair and the layout name a test target as the manifest does (`My-LibTests`); the
/// runners, their `--filter` and `#fileID` name its module (`My_LibTests`). This type translates where
/// the two meet: ``module(ofTarget:)`` on the way to a runner, ``key(_:)`` on the way back.
public struct TestModuleNames: Hashable, Sendable {
    /// Module name → target name, for the targets whose two names differ.
    private var targets: [String: String] = [:]

    /// - Parameter targets: the test targets' names. One whose name is a module name already is never
    ///   taken for another target's module.
    public init(targets names: some Sequence<String> = []) {
        let all = Set(names)
        for name in all.sorted() {
            let module = Self.module(ofTarget: name)
            if module != name, !all.contains(module), targets[module] == nil {
                targets[module] = name
            }
        }
    }

    /// `key`, read from a runner's ID, with the target's name in place of its module's.
    func key(_ key: TestKey) -> TestKey {
        guard let target = targets[key.module] else {
            return key
        }
        var named = key
        named.module = target
        return named
    }

    /// SwiftPM's `c99name`: each character a C99 identifier cannot hold becomes `_`, and so does a digit at
    /// the start (`swift package describe` at 6.4.4: `iOS-BLE-Tests` → `iOS_BLE_Tests`, `9Lives` → `_Lives`,
    /// `ẞTests` → `_Tests`). ``C99Identifier`` holds the characters.
    static func module(ofTarget name: String) -> String {
        var module = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            let isLeadingDigit = module.isEmpty && C99Identifier.isDigit(scalar)
            module.append(C99Identifier.allows(scalar) && !isLeadingDigit ? scalar : "_")
        }
        return String(module)
    }
}
