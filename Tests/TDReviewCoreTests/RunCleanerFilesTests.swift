import Foundation
@testable import TDReviewCore
import Testing

/// E135: the folders and lock files, where ``RunCleanerTests`` has the processes.
@Suite("td-review clean: a dead run's files go, whatever a test did to them, and nobody else's")
struct RunCleanerFilesTests {
    private typealias Place = CleanerPlace

    @Test("A name that would change how the terminal shows it is quoted, and links aren't followed")
    func oddNames() throws {
        let place = Place()
        let other = place.temporary.appendingPathComponent("mine")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: place.root, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: place.root + "/\u{1B}[2J", withDestinationPath: other.path)
        let outcome = place.cleaner().clean()
        #expect(outcome.lines.first?.hasPrefix("\"\\033[2J\": ") == true)
        #expect(FileManager.default.fileExists(atPath: other.path))
        #expect(!outcome.hasFailed)
    }

    @Test("Ages and sizes")
    func agesAndSizes() {
        #expect([-5, 59, 60, 7_200, 200_000].map(RunCleaner.age) == ["0 s", "59 s", "1 min", "2 h", "2 d"])
        #expect([0, 999, 1_000, 64_900_000, 2_000_000_000].map(RunCleaner.size)
            == ["0 bytes", "999 bytes", "1 KB", "64 MB", "2 GB"])
    }

    @Test("A pipe or a link that the tested code puts in the sessions file's place neither blocks nor is followed")
    func plantedFile() throws {
        let place = Place()
        let run = try place.run("PLANTED")
        try #require(mkfifo(run + "/sessions", 0o600) == 0)
        ScratchRuns.record(session: getpid(), in: run)
        try FileManager.default.removeItem(atPath: run + "/sessions")
        let other = place.temporary.appendingPathComponent("notes.txt")
        try Data("mine\n".utf8).write(to: other)
        try FileManager.default.createSymbolicLink(atPath: run + "/sessions", withDestinationPath: other.path)
        ScratchRuns.record(session: getpid(), in: run)
        #expect(try String(contentsOf: other, encoding: .utf8) == "mine\n")
    }

    @Test("A link in place of the folder with the runs, or of a run, is left alone with what it points to")
    func links() throws {
        let place = Place()
        let files = FileManager.default
        let mine = place.temporary.appendingPathComponent("thesis")
        try files.createDirectory(at: mine, withIntermediateDirectories: true)
        try Data("text".utf8).write(to: mine.appendingPathComponent("chapter.txt"))
        try files.createSymbolicLink(atPath: place.root, withDestinationPath: mine.path)
        let refused = place.cleaner().clean()
        #expect(refused.hasFailed)
        #expect(refused.lines == ["\(place.root) is a link or not your own, so nothing was done"])
        #expect(files.fileExists(atPath: mine.appendingPathComponent("chapter.txt").path))

        try files.removeItem(atPath: place.root)
        _ = try place.run("DEAD")
        try files.createSymbolicLink(atPath: place.root + "/LINK", withDestinationPath: "/")
        let outcome = place.cleaner().clean()
        #expect(!outcome.hasFailed)
        #expect(outcome.lines.contains("LINK: left, as it is no folder of yours"))
        #expect(!place.exists("DEAD"))
    }

    @Test("Lock files of a dead run go, but not with --dry-run")
    func lockFiles() throws {
        let place = Place()
        _ = try place.run("KILLED")
        let lock = try place.lock("KILLED")
        #expect(place.cleaner(dry: true).clean().lines.last
            == "would remove 1 run directory from \(place.root) and 1 SwiftPM lock file")
        #expect(FileManager.default.fileExists(atPath: lock))
        #expect(place.cleaner().clean().lines.last
            == "removed 1 run directory from \(place.root) and 1 SwiftPM lock file")
        #expect(!FileManager.default.fileExists(atPath: lock))
    }

    @Test("A lock file that a run's process makes before clean has stopped it goes too")
    func laterLock() throws {
        let place = Place()
        _ = try place.run("KILLED")
        let lock = try place.lock("KILLED")
        let later = lock.replacing("_base_", with: "_head_")
        let outcome = place.cleaner().clean { line in
            if line.hasPrefix("KILLED") {
                FileManager.default.createFile(atPath: later, contents: Data())
            }
        }
        #expect(outcome.lines.last?.hasSuffix(" and 2 SwiftPM lock files") == true, "\(outcome.lines)")
        #expect(!FileManager.default.fileExists(atPath: later))
    }

    @Test("A folder that a test left read-only is removed as well")
    func readOnly() throws {
        let place = Place()
        let run = try place.run("KILLED")
        try FileManager.default.createDirectory(atPath: run + "/a/b", withIntermediateDirectories: true)
        try Data().write(to: URL(fileURLWithPath: run + "/a/b/file"))
        chmod(run + "/a/b", 0o500)
        chmod(run + "/a", 0)
        let outcome = place.cleaner().clean()
        #expect(!outcome.hasFailed)
        #expect(!place.exists("KILLED"))
    }

    #if canImport(Darwin)
    @Test("What can't be removed is named with the reason, and counted")
    func notRemoved() throws {
        let place = Place()
        let run = try place.run("KILLED")
        let lock = try place.lock("KILLED")
        let file = run + "/fixed"
        try Data().write(to: URL(fileURLWithPath: file))
        for path in [file, lock] {
            try #require(chflags(path, UInt32(UF_IMMUTABLE)) == 0)
        }
        defer {
            for path in [file, lock] {
                chflags(path, 0)
            }
        }
        var said: [String] = []
        let outcome = place.cleaner().clean { said.append($0) }
        #expect(outcome.hasFailed)
        #expect(said == outcome.lines)
        #expect(said.first?.hasSuffix("; could not be removed: Operation not permitted (fixed)") == true, "\(said)")
        #expect(said.dropFirst().first
            == "\(URL(fileURLWithPath: lock).lastPathComponent): could not be removed: Operation not permitted")
        #expect(said.last == "removed 0 run directories from \(place.root); 1 could not be removed")
    }
    #endif

    @Test("A folder's size is what it takes on the disk")
    func sizeOnDisk() throws {
        let place = Place()
        let run = try place.run("KILLED")
        let file = try #require(fopen(run + "/sparse", "w"))
        ftruncate(fileno(file), 25_000_000_000)
        fclose(file)
        try Data(count: 1_000_000).write(to: URL(fileURLWithPath: run + "/whole"))
        try FileManager.default.linkItem(atPath: run + "/whole", toPath: run + "/again")
        #expect((1_000_000..<2_000_000).contains(RunCleaner.bytes(in: run)))
    }
}
