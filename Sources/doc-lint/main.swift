import DocLint
import Foundation

// `swift run doc-lint [--root <path>]`: prints one violation per line (`path:line: message`,
// sorted) and exits 1 if there are any; otherwise prints a one-line summary and exits 0.
// Usage errors and a root without the PRD exit 2.

let usage = "usage: doc-lint [--root <path>]"
var arguments = CommandLine.arguments.dropFirst()
var root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

while let argument = arguments.popFirst() {
    switch argument {
    case "--root":
        guard let path = arguments.popFirst() else {
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            exit(2)
        }
        root = URL(fileURLWithPath: path)

    case "-h", "--help":
        print(usage)
        exit(0)

    default:
        FileHandle.standardError.write(Data("doc-lint: unexpected argument \(argument)\n\(usage)\n".utf8))
        exit(2)
    }
}

do {
    let report = try DocLinter.lint(root: root)
    for violation in report.violations {
        print(violation)
    }
    if report.violations.isEmpty {
        print(report.summary)
        exit(0)
    }
    FileHandle.standardError.write(Data((report.summary + "\n").utf8))
    exit(1)
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(2)
}
