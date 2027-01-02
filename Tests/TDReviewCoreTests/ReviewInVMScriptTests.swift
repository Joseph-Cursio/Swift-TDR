#if os(macOS)
import Foundation
import Testing

/// E154: `Scripts/review-in-vm.sh` with stand-ins for `tart`, `swift` and `td-review`. The "machine" is a folder with a
/// home of its own, so what the script does in there and on this Mac is checked, and not what a machine keeps in.
@Suite("Code that isn't trusted: what the script gives the virtual machine, and what it does with the answer (E154)")
struct ReviewInVMScriptTests {
    private let machine: StandInMachine

    init() throws {
        machine = try StandInMachine()
    }

    @Test("TD-Review gets the names that were given, and the main branches to choose the base from")
    func names() throws {
        let run = try machine.review("topic", "--format", "json")
        #expect(run.status == 0)
        #expect(run.stdout == "pr --head topic --format json\nmain upstream/main\n")
        #expect(try machine.review("topic", "--base=main").stdout.hasPrefix("pr --head topic --base main\n"))
        let commit = try machine.git.git("rev-parse", "topic~1")
        #expect(try machine.review("topic", "--base", "topic~1").stdout.hasPrefix("pr --head topic --base topic~1\n"))
        #expect(try machine.review(commit, "--base", "main").stdout.hasPrefix("pr --head \(commit) --base main\n"))
    }

    @Test("Without its dependencies no package is reviewed: the script says so and exits 2")
    func dependencies() throws {
        let run = try machine.review("topic", environment: ["RESOLVE": "no such host"])
        #expect(run.status == 2)
        #expect(run.stdout.isEmpty)
        #expect(run.stderr.contains("there is no network in here:\nerror: no such host\n"))
        // A missing folder is for the report to tell.
        let missing = ["RESOLVE": "the package at '/Helper' cannot be accessed"]
        #expect(try machine.review("topic", environment: missing).status == 0)
        // A manifest that can't be read isn't a matter of the network.
        #expect(try machine.review("topic", environment: ["RESOLVE": "no such host", "DUMP": "1"]).status == 0)
    }

    @Test("Control characters and bytes that aren't text don't reach the terminal, and the rest does")
    func printable() throws {
        let run = try machine.review("topic", environment: ["SAY": #"a\033[31m\tb\377c\342\200\256\n\303\251"#])
        #expect(run.stdout == "a[31m\tb\u{FFFD}c\n\u{E9}")
    }

    @Test("E156: the lines that say which step a run is at come one by one, and not when it is over")
    func progress() throws {
        let run = try machine.review(
            ["topic"], environment: ["STEP": "  41 s  new code: building"], reader: .watcher
        )
        #expect(run.status == 0)
    }

    @Test("An exit code that isn't TD-Review's reads as no complete report", arguments: [
        (2, 2), (3, 3), (1, 1), (137, 1),
    ] as [(Int, Int32)])
    func exitCodes(inside: Int, outside: Int32) throws {
        let run = try machine.review("topic", environment: ["CODE": "\(inside)"])
        #expect(run.status == outside)
        #expect(run.stderr.contains("no complete report") == (outside == 1))
    }

    @Test("Each run deletes its machine, and one that a killed run left behind, but no other")
    func machines() throws {
        let running = "td-review-run-\(ProcessInfo.processInfo.processIdentifier)"
        // No process has this number: it is above the system's highest.
        try machine.add("td-review-run-99999999", running, "mine")
        let run = try machine.review("topic")
        #expect(run.stderr.contains("removing td-review-run-99999999"))
        #expect(try machine.names() == ["td-review-golden", running, "mine"])
        #expect(try machine.leftFiles().isEmpty)
    }

    @Test("Of the temporary files, only the folders of killed runs are removed")
    func temporaryFiles() throws {
        try machine.addTemporary("td-review-vm.99999999.abcdef/share/x")
        try machine.addTemporary("td-review-vm.sh.backup/x", "td-review-vm.1.abcdef")
        #expect(try machine.review("topic").status == 0)
        #expect(try machine.leftFiles() == ["td-review-vm.1.abcdef", "td-review-vm.sh.backup"])
    }

    @Test("A report that can't be written in full is no complete report")
    func unwritable() throws {
        let run = try machine.review(["topic"], environment: ["SAY": "%0200000d"], reader: .nobody)
        #expect(run.status == 1)
        #expect(run.stderr.contains("the report could not be written"))
    }

    @Test("What can't work stops before a machine starts", arguments: [
        ["topic", "--head", "main"], ["topic", "--config=x"], ["nosuch"], ["topic", "--base", "nosuch"],
        ["--base", "main"], ["topic", "--base", ""], ["topic", "--base="],
    ])
    func refused(arguments: [String]) throws {
        let run = try machine.review(arguments)
        #expect(run.status == 2)
        #expect(run.stderr.hasPrefix("error: "))
        #expect(!run.stderr.contains("starting"))
    }
}
#endif
