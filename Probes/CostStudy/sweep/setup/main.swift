import Foundation
import RevidCore

// Times E109's keychain setup without a test process: guest.sh beside this file builds it against RevidCore.
// Usage: setup <scratch directory> <repetitions>. Prints one line per repetition: variant, seconds.

let scratch = CommandLine.arguments[1]
let repetitions = Int(CommandLine.arguments[2]) ?? 20
let clock = ContinuousClock()

/// `TestKeychain.commands(home:)`, which is internal to RevidSwiftProfile.
func commands(_ keychain: String) -> [[String]] {
    [
        ["create-keychain", "-p", "", keychain],
        ["set-keychain-settings", keychain],
        ["unlock-keychain", "-p", "", keychain],
        ["list-keychains", "-d", "user", "-s", keychain],
        ["default-keychain", "-d", "user", "-s", keychain],
    ]
}

func freshHome(_ name: String) throws -> (home: String, keychain: String) {
    let home = "\(scratch)/\(name)"
    for directory in ["tmp", "Library/Keychains", "Library/Preferences"] {
        try FileManager.default.createDirectory(atPath: "\(home)/\(directory)", withIntermediateDirectories: true)
    }
    return (home, "\(home)/Library/Keychains/revid-test.keychain-db")
}

func supervise(_ executable: String, _ arguments: [String], home: String) throws {
    let environment = [
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": home, "CFFIXED_USER_HOME": home, "TMPDIR": "\(home)/tmp/",
        "TZ": "UTC", "LC_ALL": "C",
    ]
    let outcome = try SupervisedProcess.run(ProcessRequest(
        executable: executable, arguments: arguments, environment: environment, directory: home,
        logPath: "\(home)/log.txt", inactivityTimeout: 30
    ))
    guard outcome.termination == .exited(0) else {
        fatalError("\(executable) \(arguments.first ?? "") did not exit 0")
    }
}

func listProcesses() throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/ps")
    process.arguments = ["-A", "-o", "pid=", "-o", "ppid="]
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    _ = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
}

func report(_ variant: String, _ body: () throws -> Void) throws {
    let spent = try clock.measure(body)
    let seconds = Double(spent.components.seconds) + Double(spent.components.attoseconds) / 1e18
    print("\(variant)\t\(String(format: "%.3f", seconds))")
}

for index in 1...repetitions {
    let five = try freshHome("five-\(index)")
    try report("five-supervised") {
        for arguments in commands(five.keychain) {
            try supervise("/usr/bin/security", arguments, home: five.home)
        }
    }
    let one = try freshHome("one-\(index)")
    let script = commands(one.keychain).map { command in
        "/usr/bin/security " + command.map { "'\($0)'" }.joined(separator: " ")
    }
    try report("one-supervised") {
        try supervise("/bin/sh", ["-c", script.joined(separator: " && ")], home: one.home)
    }
    let idle = try freshHome("true-\(index)")
    try report("true-supervised") { try supervise("/usr/bin/true", [], home: idle.home) }
    try report("ps") { try listProcesses() }
}
