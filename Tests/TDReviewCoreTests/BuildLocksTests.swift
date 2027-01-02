import Foundation
import TDReviewCore
import Testing

/// NFR-7, E13, E157: which files in the temporary directories are SwiftPM's locks for which run.
@Suite("SwiftPM's lock files for a run are found and removed wherever a build put them")
final class BuildLocksTests {
    /// Without links in it, as SwiftPM spells it in the names.
    private let folder: String
    private var root: String { folder + "/td-review-arms" }
    private var start: String { folder.replacing("/", with: "_") }

    init() throws {
        let made = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-locks-\(UUID().uuidString)")
        for name in ["system", "own", "a:b"] {
            try FileManager.default.createDirectory(
                at: made.appendingPathComponent(name), withIntermediateDirectories: true
            )
        }
        let resolved = try #require(realpath(made.path, nil))
        defer { free(resolved) }
        folder = String(cString: resolved)
    }

    deinit {
        try? FileManager.default.removeItem(atPath: folder)
    }

    private func make(_ names: [String], in directory: String) {
        for name in names {
            FileManager.default.createFile(atPath: "\(folder)/\(directory)/\(name)", contents: Data())
        }
    }

    private func locks(_ directories: String...) -> BuildLocks {
        BuildLocks(root: root, directories: directories.map { "\(folder)/\($0)" })
    }

    @Test("By run, in both directories, whatever in the workspace is locked")
    func byRun() {
        let names = [
            "\(start)_td-review-arms_RUN1_base_workspace_.build.lock",
            "\(start)_td-review-arms_RUN1_base_workspace_.build_artifacts_lint_LintBinary.lock",
            "\(start)_td-review-arms_RUN1_head_workspace_Übung mono_.build_Package.resolved.lock",
        ]
        let other = "\(start)_td-review-arms_RUN2_base_workspace_.build_workspace-state.json.lock"
        make(names + ["_Users_me_.swiftpm.lock", "\(start)_td-review-arms_RUN1_notes.txt"], in: "system")
        make([other, names[0]], in: "own")
        #expect(locks("system", "own").byRun() == [
            "RUN1": ([names[0]].map { "\(folder)/own/\($0)" } + names.map { "\(folder)/system/\($0)" }).sorted(),
            "RUN2": ["\(folder)/own/\(other)"],
        ])
    }

    @Test("Runs in another folder of the same name are somebody else's")
    func otherRoots() {
        make(["_private_var_T_td-review-arms_RUN1_base_workspace_.build.lock"], in: "system")
        #expect(locks("system").byRun().isEmpty)
    }

    @Test("A name that SwiftPM cut at its start still counts")
    func cutName() {
        make(["\("\(start)_td-review-arms_RUN1_base_workspace_.build.lock".dropFirst(9))"], in: "system")
        #expect(locks("system").byRun().keys.sorted() == ["RUN1"])
    }

    @Test("A run's folder above the root, as when TD-Review's own tests run in a review, isn't taken for the run")
    func nestedRoot() {
        let inner = "\(folder)/td-review-arms/OUTER/tmp/td-review-arms"
        make(["\(start)_td-review-arms_OUTER_tmp_td-review-arms_RUN1_base_workspace_.build.lock"], in: "system")
        #expect(BuildLocks(root: inner, directories: [folder + "/system"]).byRun().keys.sorted() == ["RUN1"])
    }

    @Test("A root that isn't there is spelled as SwiftPM would: links followed, and a colon replaced")
    func rootSpelling() throws {
        try FileManager.default.createSymbolicLink(atPath: folder + "/link", withDestinationPath: folder + "/a:b")
        make(["\(start)_a_b_td-review-arms_RUN1_base_workspace_.build.lock"], in: "system")
        let locks = BuildLocks(root: folder + "/link/td-review-arms", directories: [folder + "/system"])
        #expect(locks.byRun().keys.sorted() == ["RUN1"])
    }

    @Test("A run and td-review clean look where SwiftPM does, and in the system's directory")
    func usualDirectories() {
        func usual(_ environment: [String: String]) -> [String] {
            BuildLocks.usualDirectories(environment: environment, system: "/system/")
        }
        #expect(usual(["TMPDIR": "/own/", "HOME": "/home"]) == ["/own/", "/system/"])
        #expect(usual(["TMP": "/two", "TEMP": "/one"]) == ["/one", "/two", "/system/"])
        #expect(usual([:]) == ["/system/"])
    }

    @Test("A directory is read once, however it is spelled, and one that isn't there isn't")
    func directories() throws {
        let name = "\(start)_td-review-arms_RUN1_base_workspace_.build.lock"
        make([name], in: "system")
        try FileManager.default.createSymbolicLink(
            atPath: folder + "/link", withDestinationPath: folder + "/system"
        )
        let given = ["\(folder)/link/", "\(folder)/system", "\(folder)/system/", "\(folder)/none", ""]
        #expect(BuildLocks(root: root, directories: given).byRun() == ["RUN1": ["\(folder)/system/\(name)"]])
        // SwiftPM uses no path that depends on where it is.
        let relative = String(repeating: "../", count: 64) + folder.dropFirst() + "/system"
        #expect(BuildLocks(root: root, directories: [relative]).byRun().isEmpty)
    }

    @Test("Only the run's own are removed")
    func remove() throws {
        let names = ["RUN1", "RUN2", "RUN11"].map { "\(start)_td-review-arms_\($0)_base_workspace_.build.lock" }
        make(names, in: "system")
        make(names, in: "own")
        locks("system", "own").remove(ofRun: "RUN1")
        for directory in ["system", "own"] {
            let left = try FileManager.default.contentsOfDirectory(atPath: "\(folder)/\(directory)")
            #expect(Set(left) == Set(names.dropFirst()))
        }
    }

    @Test("The names in a folder are what Foundation finds, hidden and odd ones too")
    func names() throws {
        make([".keep", "é", "two words", String(repeating: "n", count: 255)], in: "own")
        try FileManager.default.createDirectory(atPath: folder + "/own/deep/er", withIntermediateDirectories: true)
        let expected = try FileManager.default.contentsOfDirectory(atPath: folder + "/own")
        #expect(expected.count == 5)
        #expect(FileNames.all(in: folder + "/own").sorted() == expected.sorted())
        #expect(FileNames.all(in: folder + "/none").isEmpty)
    }
}
