import Foundation
import Security
import Testing

/// #20, E109: what a test process sees of the Keychain under `revid pr`, from inside it. round3.sh
/// puts a generic password named `revid-e109-login` in the account's login keychain first (`-A`, so
/// no application list stands in the way). One line per step goes to
/// `/tmp/revid-e109-probe/<pid>.tsv` as the step ends, so a step that blocks shows where.
@Test("The Keychain under revid's fresh home: login item, interactive write, explicit login path")
func keychainUnderRevid() {
    let log = ProbeLog()
    let environment = ProcessInfo.processInfo.environment
    let home = environment["HOME"] ?? ""
    log.record("home", home)
    log.record("default", KeychainCalls.tool(["default-keychain", "-d", "user"]))
    log.record("search-list", KeychainCalls.tool(["list-keychains", "-d", "user"]))
    // 1. The login item, by name, through the process's search list.
    log.record("login-read", "\(KeychainCalls.copy(service: KeychainCalls.loginService))")
    // 2. A write with user interaction allowed (the default), read back, located, deleted.
    let service = "revid-e109-add-\(UUID().uuidString)"
    log.record("add-service", service)
    log.record("add", "\(KeychainCalls.add(service: service))")
    log.record("add-read", "\(KeychainCalls.copy(service: service))")
    let testKeychain = home + "/Library/Keychains/revid-test.keychain-db"
    log.record("add-in-test-keychain", KeychainCalls.tool(["find-generic-password", "-s", service, testKeychain]))
    let account = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? ""
    let login = account + "/Library/Keychains/login.keychain-db"
    log.record("add-in-login-keychain", KeychainCalls.tool(["find-generic-password", "-s", service, login]))
    // 3. The login keychain named by path: the search list is no barrier (not NFR-10's isolation).
    log.record("login-by-path", KeychainCalls.tool(["find-generic-password", "-s", KeychainCalls.loginService, "-w", login]))
    log.record("delete", "\(KeychainCalls.delete(service: service))")
    log.record("done", "1")
}

/// Appends `step <TAB> value` lines to this process's file.
struct ProbeLog {
    let path: String

    init() {
        let directory = "/tmp/revid-e109-probe"
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        path = directory + "/\(getpid()).tsv"
        FileManager.default.createFile(atPath: path, contents: nil)
    }

    func record(_ step: String, _ value: String) {
        let flat = value.replacingOccurrences(of: "\n", with: " | ").replacingOccurrences(of: "\t", with: " ")
        guard let handle = FileHandle(forWritingAtPath: path) else {
            return
        }
        handle.seekToEndOfFile()
        handle.write(Data("\(step)\t\(flat)\n".utf8))
        handle.closeFile()
    }
}

/// The calls the probe makes: file-based keychain items (no data-protection flag) and `security`.
enum KeychainCalls {
    static let loginService = "revid-e109-login"

    static func query(_ service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "a",
        ]
    }

    static func add(service: String) -> OSStatus {
        var item = query(service)
        item[kSecValueData as String] = Data("v".utf8)
        return SecItemAdd(item as CFDictionary, nil)
    }

    static func copy(service: String) -> OSStatus {
        var item = query(service)
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        return SecItemCopyMatching(item as CFDictionary, &result)
    }

    static func delete(service: String) -> OSStatus {
        SecItemDelete(query(service) as CFDictionary)
    }

    /// `/usr/bin/security` with the test process's environment, stopped after 20 s: its exit status
    /// and output, or why it did not finish.
    static func tool(_ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return "not started: \(error)"
        }
        if finished.wait(timeout: .now() + 20) == .timedOut {
            process.terminate()
            _ = finished.wait(timeout: .now() + 5)
            return "no exit within 20 s; stopped"
        }
        let output = String(bytes: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return "exit \(process.terminationStatus): \(output.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}
