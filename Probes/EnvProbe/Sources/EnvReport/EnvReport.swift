import Foundation
import Security

/// What one test process sees of its locale, time zone, home, temporary directory, preferences
/// and Keychain (§12.6, EX-10, EX-11). Each test writes one JSON file per process; `run.sh`
/// scrubs and collects them.
///
/// Nothing is left behind: the `UserDefaults` suite and both Keychain items carry a fresh UUID in
/// their names and are removed in the same call, and the removal is checked.
public enum EnvReport {
    /// A fixed path, because revid passes no variable of its own through to a test process.
    public static let outputDirectory = "/private/tmp/revid-env-probe-out"

    /// Collects the report, writes it to `outputDirectory`, and returns it.
    @discardableResult
    public static func write(framework: String) throws -> [String: Any] {
        // No Keychain prompt can block the probe: a call that needs one fails instead.
        SecKeychainSetUserInteractionAllowed(false)
        var report: [String: Any] = [
            "framework": framework,
            "arguments": CommandLine.arguments,
            "processName": ProcessInfo.processInfo.processName,
            "bundleIdentifier": value(Bundle.main.bundleIdentifier),
            "environment": environment(),
            "locale": locale(),
            "timeZone": timeZone(),
            "home": home(),
            "temporary": temporary(),
            "userDefaults": userDefaults(),
            "legacyKeychain": legacyKeychain(),
        ]
        report["secItem"] = [
            "fileBasedKeychain": secItem(dataProtection: false),
            "dataProtectionKeychain": secItem(dataProtection: true),
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
        let path = "\(outputDirectory)/\(framework)-\(getpid()).json"
        try data.write(to: URL(fileURLWithPath: path))
        print("EnvProbe report: \(path)")
        return report
    }

    static func value(_ string: String?) -> Any { string ?? NSNull() }

    static func variable(_ name: String) -> Any { value(ProcessInfo.processInfo.environment[name]) }

    /// The variables revid sets or that could steer a locale; only a count of the rest, so no
    /// value of the developer's own environment reaches a capture.
    static func environment() -> [String: Any] {
        let names = [
            "CFFIXED_USER_HOME", "DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH", "HOME", "LANG", "LC_ALL", "SWIFT_BACKTRACE",
            "SWIFT_DETERMINISTIC_HASHING",
            "TMPDIR", "TZ",
        ]
        var result: [String: Any] = ["variableCount": ProcessInfo.processInfo.environment.count]
        for name in names {
            result[name] = variable(name)
        }
        return result
    }

    static func locale() -> [String: Any] {
        let fixedDate = Date(timeIntervalSince1970: 1_741_953_600) // 2025-03-14T12:00:00Z
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        let numberFormatter = NumberFormatter()
        numberFormatter.numberStyle = .decimal
        let standard = UserDefaults.standard
        let arguments = standard.volatileDomain(forName: UserDefaults.argumentDomain)
        let global = standard.persistentDomain(forName: UserDefaults.globalDomain)
        // The C library's locale from LC_ALL / LANG, then back to "C".
        let cLocale = setlocale(LC_ALL, "").map { String(cString: $0) }
        setlocale(LC_ALL, "C")
        return [
            "current": Locale.current.identifier,
            "autoupdatingCurrent": Locale.autoupdatingCurrent.identifier,
            "preferredLanguages": Locale.preferredLanguages,
            "decimalSeparator": value(Locale.current.decimalSeparator),
            "formattedNumber": value(numberFormatter.string(from: 1_234.5)),
            "formattedDate": dateFormatter.string(from: fixedDate),
            "appleLocaleFromStandardDefaults": value(standard.string(forKey: "AppleLocale")),
            "appleLocaleInArgumentDomain": value(arguments["AppleLocale"] as? String),
            "appleLocaleInGlobalDomain": value(global?["AppleLocale"] as? String),
            "cLibraryLocaleFromEnvironment": value(cLocale),
        ]
    }

    static func timeZone() -> [String: Any] {
        [
            "current": TimeZone.current.identifier,
            "abbreviation": value(TimeZone.current.abbreviation()),
            "secondsFromGMT": TimeZone.current.secondsFromGMT(),
            "autoupdatingCurrent": TimeZone.autoupdatingCurrent.identifier,
        ]
    }

    /// The account's own home from the user database, which no variable redirects.
    static var accountHome: String {
        guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else { return "" }
        return String(cString: directory)
    }

    /// A path with symbolic links resolved, so `/tmp` and `/private/tmp` compare equal.
    static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func home() -> [String: Any] {
        let manager = FileManager.default
        let homeVariable = ProcessInfo.processInfo.environment["HOME"]
        return [
            "NSHomeDirectory": NSHomeDirectory(),
            "homeDirectoryForCurrentUser": manager.homeDirectoryForCurrentUser.path,
            "libraryDirectory": value(manager.urls(for: .libraryDirectory, in: .userDomainMask).first?.path),
            "cachesDirectory": value(manager.urls(for: .cachesDirectory, in: .userDomainMask).first?.path),
            "accountHome": accountHome,
            "NSHomeDirectoryFollowsHOME": homeVariable.map { resolved(NSHomeDirectory()) == resolved($0) } ?? false,
        ]
    }

    static func confstrValue(_ name: Int32) -> Any {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(name, &buffer, buffer.count) > 0 else { return NSNull() }
        return String(cString: buffer)
    }

    static func temporary() -> [String: Any] {
        let variable = ProcessInfo.processInfo.environment["TMPDIR"]
        return [
            "NSTemporaryDirectory": NSTemporaryDirectory(),
            "fileManagerTemporaryDirectory": FileManager.default.temporaryDirectory.path,
            "darwinUserTempDir": confstrValue(_CS_DARWIN_USER_TEMP_DIR),
            "darwinUserCacheDir": confstrValue(_CS_DARWIN_USER_CACHE_DIR),
            "NSTemporaryDirectoryFollowsTMPDIR": variable.map { resolved(NSTemporaryDirectory()) == resolved($0) } ?? false,
        ]
    }

    /// Where a `UserDefaults(suiteName:)` write lands: under `NSHomeDirectory()` (the redirected
    /// home, when there is one), the account's own home, or neither. The suite is removed afterwards and the removal checked.
    static func userDefaults() -> [String: Any] {
        let suite = "revid-m0-envprobe-\(UUID().uuidString)"
        let redirected = NSHomeDirectory() + "/Library/Preferences/\(suite).plist"
        let account = accountHome + "/Library/Preferences/\(suite).plist"
        guard let defaults = UserDefaults(suiteName: suite) else { return ["error": "no suite"] }
        defaults.set("probe", forKey: "probe")
        let synchronized = CFPreferencesAppSynchronize(suite as CFString)
        let manager = FileManager.default
        var landed: [String] = []
        for _ in 0..<30 where landed.isEmpty {
            if manager.fileExists(atPath: redirected) {
                landed.append(account == redirected ? "NSHomeDirectory() = account home" : "NSHomeDirectory()")
            }
            if account != redirected, manager.fileExists(atPath: account) { landed.append("account home") }
            if landed.isEmpty { usleep(100_000) }
        }
        defaults.removePersistentDomain(forName: suite)
        CFPreferencesAppSynchronize(suite as CFString)
        usleep(500_000)
        for path in [redirected, account] where manager.fileExists(atPath: path) {
            try? manager.removeItem(atPath: path)
        }
        let left = [redirected, account].filter { manager.fileExists(atPath: $0) }
        return [
            "suite": "revid-m0-envprobe-<uuid>",
            "synchronized": synchronized,
            "plistLandedIn": landed.isEmpty ? ["neither"] : landed,
            "plistsLeftAfterCleanup": left.count,
        ]
    }

    static func message(_ status: OSStatus) -> String {
        (SecCopyErrorMessageString(status, nil) as String?) ?? ""
    }

    static func path(of keychain: SecKeychain) -> Any {
        var length: UInt32 = UInt32(PATH_MAX)
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard SecKeychainGetPath(keychain, &length, &buffer) == errSecSuccess else { return NSNull() }
        return String(cString: buffer)
    }

    static func legacyKeychain() -> [String: Any] {
        var result: [String: Any] = [:]
        var keychain: SecKeychain?
        let status = SecKeychainCopyDefault(&keychain)
        result["copyDefaultStatus"] = Int(status)
        result["copyDefaultMessage"] = message(status)
        result["defaultPath"] = keychain.map(path(of:)) ?? NSNull()
        var list: CFArray?
        let listStatus = SecKeychainCopySearchList(&list)
        result["searchListStatus"] = Int(listStatus)
        let keychains = (list as? [SecKeychain]) ?? []
        result["searchList"] = keychains.map(path(of:))
        return result
    }

    /// SecItemAdd of a dummy generic password with a unique service name, which keychain it
    /// landed in, then SecItemDelete and a SecItemCopyMatching that must find nothing.
    static func secItem(dataProtection: Bool) -> [String: Any] {
        let service = "revid-m0-probe-\(UUID().uuidString)"
        var base: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: "revid-m0-probe",
        ]
        if dataProtection {
            base[kSecUseDataProtectionKeychain] = true
        }
        var add = base
        add[kSecValueData] = Data("probe".utf8)
        add[kSecAttrLabel] = service
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        var result: [String: Any] = [
            "service": "revid-m0-probe-<uuid>",
            "addStatus": Int(addStatus),
            "addMessage": message(addStatus),
        ]
        if addStatus == errSecSuccess {
            var query = base
            query[kSecReturnAttributes] = true
            query[kSecReturnRef] = true
            query[kSecMatchLimit] = kSecMatchLimitOne
            var found: CFTypeRef?
            let findStatus = SecItemCopyMatching(query as CFDictionary, &found)
            result["findStatus"] = Int(findStatus)
            if let attributes = found as? [String: Any] {
                result["accessGroup"] = value(attributes[kSecAttrAccessGroup as String] as? String)
                if let reference = attributes[kSecValueRef as String] as CFTypeRef?,
                   CFGetTypeID(reference) == SecKeychainItemGetTypeID() {
                    var keychain: SecKeychain?
                    // swiftlint:disable:next force_cast
                    let item = reference as! SecKeychainItem
                    let status = SecKeychainItemCopyKeychain(item, &keychain)
                    result["keychainPath"] = status == errSecSuccess ? (keychain.map(path(of:)) ?? NSNull()) : NSNull()
                } else {
                    result["keychainPath"] = "not a file-based keychain item"
                }
            }
        }
        var deleteStatus = SecItemDelete(base as CFDictionary)
        if addStatus == errSecSuccess, deleteStatus != errSecSuccess {
            deleteStatus = SecItemDelete(base as CFDictionary)
        }
        result["deleteStatus"] = Int(deleteStatus)
        result["deleteMessage"] = message(deleteStatus)
        var verify = base
        verify[kSecMatchLimit] = kSecMatchLimitOne
        let verifyStatus = SecItemCopyMatching(verify as CFDictionary, nil)
        result["verifyStatus"] = Int(verifyStatus)
        result["itemGoneAfterwards"] = verifyStatus == errSecItemNotFound
        return result
    }
}
