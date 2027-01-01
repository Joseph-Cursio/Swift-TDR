import Foundation
import TDReviewCore

/// Source text for the end-to-end package.
enum CalcPackage {
    static let manifest = """
        // swift-tools-version:6.0
        import PackageDescription

        let package = Package(
            name: "Calc",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .testTarget(name: "LibTests", dependencies: ["Lib"]),
                .testTarget(name: "OtherTests", dependencies: ["Lib"]),
            ]
        )
        """

    static let library = """
        public func add(_ left: Int, _ right: Int) -> Int { left + right }
        """

    static let otherTests = """
        import Testing
        @testable import Lib

        @Suite struct OtherTests {
            @Test func stays() {
                #expect(add(7, 8) == 15)
            }
        }
        """

    static func helpers(_ value: Int) -> String {
        """
        private func baseline() -> Int { \(value) }
        """
    }

    static let baseMathTests = """
        import Testing
        @testable import Lib

        @Suite struct MathTests {
            @Test func addsSmallNumbers() {
                #expect(add(1, 2) == 3)
            }

            @Test func addsWithLocal() {
                let sum = add(2, 2)
                #expect(sum == 4)
            }

            @Test func addsLargeNumbers() {
                let left = 100
                #expect(add(left, 200) > 0)
            }

            @Test func oldName() {
                let total = add(5, 6)
                #expect(total == 11)
                #expect(total > 10)
            }

            @Test func goesAway() {
                #expect(add(0, 0) == 0)
            }

            @Test func getsDisabled() {
                #expect(add(-1, 1) == 0)
            }

            @Test func untouched() {
                #expect(add(40, 2) == 42)
            }
        }
        """

    static let headMathTests = """
        import Testing
        @testable import Lib

        @Suite struct MathTests {
            @Test func addsSmallNumbers() {
                #expect(add(1, 2) <= 3)
            }

            @Test func addsWithLocal() {
                let total = add(2, 2)
                #expect(total == 4)
            }

            @Test func addsLargeNumbers() {
                let left = 150
                #expect(add(left, 200) > 0)
            }

            @Test func newName() {
                let total = add(5, 6)
                #expect(total == 11)
                #expect(total > 10)
            }

            @Test(.disabled("flaky on CI")) func getsDisabled() {
                #expect(add(-1, 1) == 0)
            }

            @Test func untouched() {
                #expect(add(40, 2) == 42)
            }

            @Test func subtracts() {
                #expect(add(3, -1) == 2)
            }
        }
        """
}

/// A throwaway git repository holding a SwiftPM-layout package. Git runs with the user's
/// global and system config ignored and hooks off.
struct PackageRepositoryFixture {
    let root: URL

    var repository: GitRepository {
        guard let resolved = realpath(root.path, nil) else { return GitRepository(root: root.path) }
        defer { free(resolved) }
        return GitRepository(root: String(cString: resolved))
    }

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-classify-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git("init", "--quiet", "-b", "main")
    }

    @discardableResult
    func git(_ arguments: String...) throws -> String {
        try git(arguments)
    }

    @discardableResult
    func git(_ arguments: [String], input: Data? = nil) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "git", "-C", root.path,
            "-c", "user.name=TDReview Tests", "-c", "user.email=td-review-tests@example.invalid",
            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null",
        ] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        process.environment = environment
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let stdin = Pipe()
        process.standardInput = input == nil ? FileHandle.nullDevice : stdin
        try process.run()
        if let input {
            stdin.fileHandleForWriting.write(input)
            try stdin.fileHandleForWriting.close()
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GitError(command: arguments, exitStatus: process.terminationStatus, stderr: "fixture git failed")
        }
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ path: String, _ text: String) throws {
        try write(path, Data(text.utf8))
    }

    func write(_ path: String, _ data: Data) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    /// A symbolic link at `path` whose text is `target`.
    func symlink(_ path: String, to target: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: target)
    }

    /// Stages a regular file whose path is the raw bytes `path` (which need not be UTF-8)
    /// straight into the index, without touching the working tree. Commit it with
    /// ``commitIndex(_:)``, not ``commit(_:)``, which would stage its absence.
    func stageRawPath(_ path: [UInt8], contents: String) throws {
        let blob = try git(["hash-object", "-w", "--stdin"], input: Data(contents.utf8))
        var record = Data("100644 \(blob)\t".utf8)
        record.append(contentsOf: path)
        record.append(0)
        try git(["update-index", "-z", "--index-info"], input: record)
    }

    /// Commits the index as it is; returns the new commit's SHA.
    @discardableResult
    func commitIndex(_ message: String) throws -> String {
        try git("commit", "--quiet", "--allow-empty", "-m", message)
        return try git("rev-parse", "HEAD")
    }

    func delete(_ path: String) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(path))
    }

    /// Stages everything and commits; returns the new commit's SHA.
    @discardableResult
    func commit(_ message: String) throws -> String {
        try git("add", "-A")
        try git("commit", "--quiet", "--allow-empty", "-m", message)
        return try git("rev-parse", "HEAD")
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
