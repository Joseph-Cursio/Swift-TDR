import Foundation

/// Reads the machine and its load for `build-timing.json` through a ``CommandRunner``: `sysctl` and
/// `sw_vers`. A value that does not read is left out; measurements never stop a build.
public struct MachineReader {
    let runner: any CommandRunner

    /// A reader on `runner` (a ``ProcessCommandRunner`` when nil).
    public init(runner: (any CommandRunner)? = nil) {
        self.runner = runner ?? ProcessCommandRunner()
    }

    /// The model, CPU count and macOS build.
    public func machine() -> MachineInfo {
        MachineInfo(
            model: output(["sysctl", "-n", "hw.model"]),
            cpuCount: output(["sysctl", "-n", "hw.ncpu"]).flatMap { Int($0) },
            osBuild: output(["sw_vers", "-buildVersion"])
        )
    }

    /// The 1, 5 and 15 minute load averages (`sysctl -n vm.loadavg`, `{ 1.53 1.71 1.86 }`).
    public func loadAverages() -> [Double] {
        let text = output(["sysctl", "-n", "vm.loadavg"]) ?? ""
        return text.split { $0 == " " || $0 == "{" || $0 == "}" }.compactMap { Double($0) }
    }

    /// The command's trimmed standard output; nil when it fails or prints nothing.
    private func output(_ arguments: [String]) -> String? {
        guard let result = try? runner.run(arguments, standardInput: nil, environment: ["LC_ALL": "C"]),
              result.exitStatus == 0 else {
            return nil
        }
        let text = (String(bytes: result.stdout, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
