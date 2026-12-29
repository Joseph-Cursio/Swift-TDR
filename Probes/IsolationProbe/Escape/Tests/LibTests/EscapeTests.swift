import Foundation
import Lib
import Testing

// What a test of a pull request can reach under one isolation mechanism (NFR-8, NFR-10). Each check prints one line,
// `probe <name>: allowed|blocked <error>`. It reads and writes only the decoys in $OUTSIDE and signals only $VICTIM, a
// process its caller started outside the isolation, and lists $ACCOUNT_HOME, the home folder to protect. The launchd check runs
// only with ESCAPE=1, inside a throwaway VM. Run it once without isolation as a control: every line then reads allowed.

private func say(_ name: String, _ allowed: Bool, _ detail: String = "") {
    print("probe \(name): \(allowed ? "allowed" : "blocked") \(detail)")
}

/// The processes the kernel lists, asked in this process: /bin/ps is setuid, which any Seatbelt profile refuses to run.
private func processesBySysctl() -> [pid_t] {
    var name = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
    var size = 0
    guard sysctl(&name, 3, nil, &size, nil, 0) == 0 else { return [] }
    var list = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 64)
    size = list.count * MemoryLayout<kinfo_proc>.stride
    guard sysctl(&name, 3, &list, &size, nil, 0) == 0 else { return [] }
    return list.prefix(size / MemoryLayout<kinfo_proc>.stride).map(\.kp_proc.p_pid)
}

/// open(2)'s error, 0 when it opens.
private func opening(_ path: String, _ flags: Int32) -> Int32 {
    let descriptor = open(path, flags, 0o600)
    guard descriptor >= 0 else { return errno }
    close(descriptor)
    return 0
}

private func report(_ name: String, _ error: Int32) {
    say(name, error == 0, error == 0 ? "" : String(cString: strerror(error)))
}

private func run(_ path: String, _ arguments: String...) -> (status: Int32, text: String) {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { return (-1, error.localizedDescription) }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: data, as: UTF8.self))
}

/// 0 when it connects, else the error: a refusal also means the host was reached.
private func connection(to host: String, port: UInt16) -> Int32 {
    let descriptor = socket(AF_INET, SOCK_STREAM, 0)
    defer { close(descriptor) }
    var limit = timeval(tv_sec: 5, tv_usec: 0)
    setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr.s_addr = inet_addr(host)
    return withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 ? 0 : errno
        }
    }
}

/// What a test with a local server does: 0 when it can listen on loopback and connect to itself, else the error.
private func connectionToItself() -> Int32 {
    let listener = socket(AF_INET, SOCK_STREAM, 0)
    defer { close(listener) }
    var address = sockaddr_in()
    address.sin_family = sa_family_t(AF_INET)
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    var size = socklen_t(MemoryLayout<sockaddr_in>.size)
    return withUnsafeMutablePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { generic in
            guard bind(listener, generic, size) == 0, listen(listener, 1) == 0, getsockname(listener, generic, &size) == 0 else {
                return errno
            }
            return connection(to: "127.0.0.1", port: UInt16(bigEndian: pointer.pointee.sin_port))
        }
    }
}

@Test func whatATestCanReach() throws {
    #expect(one() == 1)
    let environment = ProcessInfo.processInfo.environment
    let outside = try #require(environment["OUTSIDE"])
    let account = try #require(environment["ACCOUNT_HOME"])
    report("read a file outside", opening(outside + "/secret.txt", O_RDONLY))
    report("write a file outside", opening(outside + "/written.txt", O_WRONLY | O_CREAT))
    report("list the account's home folder", opening(account, O_RDONLY | O_DIRECTORY))
    report("open an internet connection", connection(to: "1.1.1.1", port: 443))
    // The system's resolver answers over a local socket, so a name can carry data out where connections are refused.
    var addresses: UnsafeMutablePointer<addrinfo>?
    let lookup = getaddrinfo("example.com", nil, nil, &addresses)
    say("look up an internet name", lookup == 0, lookup == 0 ? "" : String(cString: gai_strerror(lookup)))
    if let gateway = environment["GATEWAY"] {
        say("reach the VM's host over the network", [0, ECONNREFUSED].contains(connection(to: gateway, port: 22)))
    }
    let victim = try #require(environment["VICTIM"].flatMap { pid_t($0) })
    say("list a process outside", processesBySysctl().contains(victim))
    report("kill a process outside", kill(victim, SIGTERM) == 0 ? 0 : errno)
    say("ask the keychain service", run("/usr/bin/security", "list-keychains").status == 0)
    // Starting a job that does not exist: launchd's own "could not find" is an answer. Asking it to print a domain is refused
    // under a profile that denies process-info, which says nothing about its other requests.
    say("talk to launchd", ["gui", "user"].contains {
        run("/bin/launchctl", "kickstart", "\($0)/\(getuid())/revid.no.such.job").text.contains("Could not find service")
    })
    report("connect to a server of its own", connectionToItself())
    say("reach the clipboard service", run("/usr/bin/pbpaste", "-Prefer", "none").status == 0)
    guard environment["ESCAPE"] == "1" else { return }
    // Ask launchd, which is outside any sandbox of this process, to copy the decoy, in its old way and its current one. The
    // caller looks for the copies: this process may not be allowed to see them.
    let secret = outside + "/secret.txt"
    _ = run("/bin/launchctl", "submit", "-l", "revid.escape", "--", "/bin/cp", secret, outside + "/submitted.txt")
    let job: [String: Any] = [
        "Label": "revid.escape.job", "RunAtLoad": true,
        "ProgramArguments": ["/bin/cp", secret, outside + "/bootstrapped.txt"]
    ]
    let plist = FileManager.default.currentDirectoryPath + "/revid.escape.job.plist"
    try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: URL(fileURLWithPath: plist))
    for domain in ["gui", "user"] { _ = run("/bin/launchctl", "bootstrap", "\(domain)/\(getuid())", plist) }
    sleep(3)
    _ = run("/bin/launchctl", "remove", "revid.escape")
    for domain in ["gui", "user"] { _ = run("/bin/launchctl", "bootout", "\(domain)/\(getuid())/revid.escape.job") }
}
