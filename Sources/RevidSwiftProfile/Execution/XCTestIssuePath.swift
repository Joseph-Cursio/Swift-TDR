import Foundation

/// SW-3, SW-26, E112, E113: tells an issue's path from text a test left unfinished on the same line.
struct XCTestIssuePath {
    /// macOS reports `/tmp` and `/var` under `/private`; the runner may use either spelling.
    private static let privatePrefix = "/private"

    /// The package root, without ``privatePrefix``.
    private let root: String?
    private let modules: [String]

    init(root: String?, cases: [XUnitTestCase]) {
        let isPrivate = root?.hasPrefix(Self.privatePrefix + "/") == true
        self.root = isPrivate ? root.map { String($0.dropFirst(Self.privatePrefix.count)) } : root
        let names = Set(cases.compactMap { $0.classname.split(separator: ".").first.map { "\($0)/" } })
        modules = names.sorted { ($0.count, $0) > ($1.count, $1) }
    }

    /// What was printed before the path, and the path: one under the package root, a `#fileID`
    /// spelling in one of the run's test modules, `<EXPR>` or `<unknown>`, or the last absolute path after a
    /// space. Any other text is taken as a path whole.
    func split(_ text: String) -> (printed: String, path: String) {
        guard let start = start(in: text) else { return ("", text) }
        return (String(text[..<start]), String(text[start...]))
    }

    private func start(in text: String) -> String.Index? {
        if let start = rootStart(in: text) { return start }
        for place in ["<EXPR>", "<unknown>"] where text.hasSuffix(place) {
            return text.index(text.endIndex, offsetBy: -place.count)
        }
        if !text.hasPrefix("/") {
            for module in modules {
                guard let range = text.range(of: module, options: .backwards) else { continue }
                // `OtherTests/A.swift` is not `Tests/A.swift` after some text.
                let before = text[..<range.lowerBound].last
                if before.map({ !$0.isLetter && !$0.isNumber && !"_/".contains($0) }) ?? true {
                    return range.lowerBound
                }
            }
        }
        return text.range(of: " /", options: .backwards).map { text.index(after: $0.lowerBound) }
    }

    /// The last place the package root is spelled: the text before the path may name a file of the package too.
    /// A root of one component (`/app`) can stand inside a path of its own (`/app/app/A.swift`), so there the
    /// path starts at the first one of its word.
    private func rootStart(in text: String) -> String.Index? {
        guard let root, let last = text.range(of: root + "/", options: .backwards)?.lowerBound else { return nil }
        var start = last
        if !root.dropFirst().contains("/") {
            let word = text[..<last].lastIndex(where: \.isWhitespace) ?? text.startIndex
            start = text[word...].range(of: root + "/")?.lowerBound ?? last
        }
        let before = text[..<start]
        return before.hasSuffix(Self.privatePrefix)
            ? text.index(start, offsetBy: -Self.privatePrefix.count) : start
    }
}
