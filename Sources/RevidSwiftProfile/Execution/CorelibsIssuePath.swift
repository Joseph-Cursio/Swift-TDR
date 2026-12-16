import Foundation

/// SW-26, E112: tells an issue's path from text a test left unfinished on the same line.
struct CorelibsIssuePath {
    private let root: String?
    private let modules: [String]

    init(root: String?, cases: [XUnitTestCase]) {
        self.root = root
        let names = Set(cases.compactMap { $0.classname.split(separator: ".").first.map { "\($0)/" } })
        modules = names.sorted { ($0.count, $0) > ($1.count, $1) }
    }

    /// What was printed before the path, and the path: one under the package root, a `#fileID`
    /// spelling in one of the run's test modules, or `<EXPR>`. Any other text is taken as a path whole.
    func split(_ text: String) -> (printed: String, path: String) {
        guard let start = start(in: text) else { return ("", text) }
        return (String(text[..<start]), String(text[start...]))
    }

    private func start(in text: String) -> String.Index? {
        if let root, let range = text.range(of: root + "/") { return range.lowerBound }
        for place in ["<EXPR>", "<unknown>"] where text.hasSuffix(place) {
            return text.index(text.endIndex, offsetBy: -place.count)
        }
        if text.hasPrefix("/") { return nil }
        for module in modules {
            guard let range = text.range(of: module, options: .backwards) else { continue }
            // `OtherTests/A.swift` is not `Tests/A.swift` after some text.
            let before = text[..<range.lowerBound].last
            if before.map({ !$0.isLetter && !$0.isNumber && !"_/".contains($0) }) ?? true { return range.lowerBound }
        }
        return nil
    }
}
