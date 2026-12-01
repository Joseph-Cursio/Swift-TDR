import Foundation
import RevidCore

/// EX-10: the toolchain and host facts of the fingerprint.
enum SwiftToolchain {
    /// The first line of `swift --version`, e.g. `Apple Swift version 6.4 (swiftlang-…)`.
    static func versionLine(environment: [String: String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "--version"]
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        guard (try? process.run()) != nil else {
            return "unknown"
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(bytes: data, encoding: .utf8) ?? ""
        return text.split(separator: "\n").first { $0.contains("Swift version") }.map(String.init) ?? "unknown"
    }

    /// `6.4` from a version line.
    static func majorMinor(_ versionLine: String) -> String? {
        guard let range = versionLine.range(of: "Swift version ") else {
            return nil
        }
        let version = versionLine[range.upperBound...].prefix { $0.isNumber || $0 == "." }
        let parts = version.split(separator: ".").prefix(2)
        return parts.count == 2 ? parts.joined(separator: ".") : nil
    }

    static var architecture: String {
        #if arch(arm64)
        "arm64"
        #elseif arch(x86_64)
        "x86_64"
        #else
        "unknown"
        #endif
    }

    /// EX-10, §12.6: the fingerprint. `locale` records the effective locale as well as the
    /// variable: Foundation's `Locale.current` on macOS follows the global AppleLocale default,
    /// not LC_ALL (`appleLocale`, read once per run).
    static func fingerprint(
        versionLine: String, channels: [String], appleLocale: String?, configured: [String: String] = [:]
    ) -> EnvironmentFingerprint {
        let all = SwiftDeterminismControls.pinned.merging(configured) { own, _ in own }
        let pinned = all.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        var locale = "LC_ALL=" + (SwiftDeterminismControls.pinned["LC_ALL"] ?? "")
        #if os(macOS)
        locale += appleLocale.map { ", AppleLocale=\($0) (what Foundation's Locale.current follows)" }
            ?? ", AppleLocale not set (Foundation's Locale.current follows the system languages)"
        #endif
        return EnvironmentFingerprint([
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "architecture": architecture,
            "toolchain": versionLine,
            "locale": locale,
            "timeZone": SwiftDeterminismControls.pinned["TZ"] ?? "",
            "pinned": pinned.joined(separator: " "),
            "channels": channels.joined(separator: "; "),
        ])
    }

    /// The global AppleLocale default as a test process sees it, from `defaults read -g`;
    /// `nil` off macOS or when it is not set.
    static func appleLocale(environment: [String: String]) -> String? {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["read", "-g", "AppleLocale"]
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let value = String(bytes: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return process.terminationStatus == 0 && !value.isEmpty ? value : nil
        #else
        nil
        #endif
    }
}
