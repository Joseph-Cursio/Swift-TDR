#if os(macOS)
import Foundation

/// What `Scripts/review-in-vm.sh` is run with in ``ReviewInVMScriptTests``: a repository with a `topic` branch, and
/// stand-ins for the programs it calls. `tart exec` runs the command here, with another home. Nothing is built.
final class StandInMachine {
    let git: GitFixture
    private let state: GitFixture

    private static let script = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Scripts/review-in-vm.sh")

    /// `tart`, as far as the script needs it. The machines are the lines of a file.
    private static let tart = #"""
    #!/bin/bash
    case $1 in
        list) cat "$STATE/machines" ;;
        clone) echo "$3" >> "$STATE/machines" ;;
        delete) grep -vFx -- "$2" "$STATE/machines" > "$STATE/rest"; mv "$STATE/rest" "$STATE/machines" ;;
        stop) if [[ -e $STATE/$2.pid ]]; then kill "$(cat "$STATE/$2.pid")"; fi ;;
        run)
            for word in "$@"; do
                if [[ $word == --dir=share:*:ro ]]; then word=${word#*:}; echo "${word%:ro}" > "$STATE/share"; fi
            done
            echo $$ > "$STATE/${!#}.pid"
            exec sleep 300 ;;
        exec)
            share=$(cat "$STATE/share") || exit 1
            shift 2
            words=()
            for word in "$@"; do words+=("${word//\/Volumes\/My Shared Files\/share/$share}"); done
            export HOME=$STATE/home
            if [[ $1 == /bin/bash ]]; then rm -rf "$HOME"; mkdir "$HOME"; fi
            exec "${words[@]}" ;;
    esac
    """#

    private static let swift = #"""
    #!/bin/bash
    case $2 in
        dump-package) exit "${DUMP:-0}" ;;
        resolve) if [[ -n ${RESOLVE:-} ]]; then echo "error: $RESOLVE"; exit 1; fi ;;
    esac
    """#

    /// Prints what it was asked and the branches it has to choose the base from, or what `SAY` says. With `STEP` it
    /// puts that on standard error, and goes on when somebody has read it.
    private static let tool = #"""
    #!/bin/bash
    if [[ $1 == classify ]]; then printf '{"header": {"base": "%s"}}' "$(git merge-base main HEAD)"; exit; fi
    if [[ -n ${SAY:-} ]]; then printf "$SAY"; exit; fi
    if [[ -n ${STEP:-} ]]; then
        echo "$STEP" >&2
        for _ in {1..100}; do if [[ -e $STATE/seen ]]; then exit; fi; sleep 0.1; done
        exit 3
    fi
    echo "$*"
    git for-each-ref --format='%(refname:short)' refs/heads/main refs/remotes | paste -s -d ' ' -
    exit "${CODE:-0}"
    """#

    /// Who takes what the script prints.
    enum Reader: String {
        case file = #"/bin/bash "$@""#
        /// Nobody, so writing the report fails as on a full disk.
        case nobody = #"{ trap '' PIPE; /bin/bash "$@" > >(exit 0); }"#
        /// Somebody who sees each line when it comes.
        case watcher = #"""
            /bin/bash "$@" 2>&1 | while IFS= read -r line; do
                if [[ $line == "$STEP" ]]; then touch "$STATE/seen"; fi
            done
            exit "${PIPESTATUS[0]}"
            """#
    }

    init() throws {
        git = try GitFixture()
        try git.write("a.txt", "a")
        try git.commit("start")
        for branch in ["upstream/main", "other/main"] {
            try git.git("update-ref", "refs/remotes/\(branch)", "HEAD")
        }
        try git.git("checkout", "--quiet", "-b", "topic")
        for text in ["b", "c"] {
            try git.write("a.txt", text)
            try git.commit(text)
        }
        try git.git("checkout", "--quiet", "main")

        state = try GitFixture(directorySuffix: " state")
        for (name, text) in [("tart", Self.tart), ("swift", Self.swift), ("td-review", Self.tool)] {
            try state.write("bin/\(name)", text)
            let path = state.root.appending(path: "bin/\(name)").path
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        try state.write("temporary/.keep", "")
        try add("td-review-golden")
    }

    deinit {
        git.remove()
        state.remove()
    }

    func add(_ machines: String...) throws {
        let known = (try? names()) ?? []
        try state.write("machines", (known + machines).joined(separator: "\n") + "\n")
    }

    func addTemporary(_ paths: String...) throws {
        for path in paths {
            try state.write("temporary/\(path)", "")
        }
    }

    func names() throws -> [String] {
        try String(contentsOf: state.root.appending(path: "machines"), encoding: .utf8)
            .split(separator: "\n")
            .map(String.init)
    }

    func review(_ arguments: String..., environment: [String: String] = [:]) throws -> CLIRun {
        try review(arguments, environment: environment)
    }

    func review(
        _ arguments: [String], environment: [String: String] = [:], reader: Reader = .file
    ) throws -> CLIRun {
        let binaries = state.root.appending(path: "bin").path
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let own = [
            "STATE": state.root.path, "PATH": "\(binaries):\(path)", "TD_REVIEW": "\(binaries)/td-review",
            "TMPDIR": state.root.appending(path: "temporary").path, "GIT_CONFIG_GLOBAL": "/dev/null",
        ]
        let command = #"cd "$1" && shift && "# + reader.rawValue
        return try CLIRun.tdReview(
            ["-c", command, "script", git.root.path, Self.script.path] + arguments,
            binary: URL(filePath: "/bin/bash"),
            adding: own.merging(environment) { _, new in new }
        )
    }

    /// What the script left in the temporary folder.
    func leftFiles() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: state.root.appending(path: "temporary").path)
            .filter { $0 != ".keep" }
            .sorted()
    }
}
#endif
