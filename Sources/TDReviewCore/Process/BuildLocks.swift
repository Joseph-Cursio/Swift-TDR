import Foundation

/// NFR-7, E13, E157: the lock files that SwiftPM leaves in the temporary directory, beside the runs' folders, for what
/// it locks in a run's workspaces. The name is the locked file's path, with `_` for `/` and `:`:
/// `_private_var_…_T_td-review-arms_<run>_base_workspace_.build.lock`.
///
/// Which files it locks depends on the package: dependencies add one, and so does each binary target, under its own
/// name. So they are looked for, not worked out.
public struct BuildLocks {
    /// The folder with the runs' folders.
    private let root: String
    /// Where a build may have put them.
    private let directories: [String]

    /// The locks of the runs in `root`, in `directories` or else the ``usualDirectories(environment:system:)``.
    public init(root: String, directories: [String] = Self.usualDirectories()) {
        self.root = Self.resolved(root)
        var seen: Set<String> = []
        // Not one relative to the folder TD-Review is in: SwiftPM doesn't use such a one.
        self.directories = directories
            .filter { $0.hasPrefix("/") }
            .map(Self.resolved)
            .filter { seen.insert($0).inserted }
    }

    /// SwiftPM uses the first of these variables that is set, and the system's directory if none is or it has no full
    /// path. On macOS Foundation, and so the folder with the runs' folders, doesn't follow `TMPDIR`. A build gets the
    /// last two only with `--pass-env`.
    public static func usualDirectories(
        environment: [String: String] = ProcessInfo.processInfo.environment, system: String = NSTemporaryDirectory()
    ) -> [String] {
        ["TMPDIR", "TEMP", "TMP"].compactMap { environment[$0] } + [system]
    }

    /// The paths of the lock files by run, sorted.
    public func byRun() -> [String: [String]] {
        // Only this root's: in a folder that users share, or that several roots do, the others' runs may be alive.
        let folded = Self.folded(root) + "_"
        let marker = Self.folded(URL(fileURLWithPath: root).lastPathComponent) + "_"
        var found: [String: [String]] = [:]
        for directory in directories {
            for name in FileNames.all(in: directory) where name.hasSuffix(".lock") {
                // SwiftPM cuts a name that is too long at its start. The root may itself be below a run's folder.
                guard let range = name.ranges(of: marker).last(where: { folded.hasSuffix(name[..<$0.upperBound]) }),
                      let end = name[range.upperBound...].firstIndex(of: "_") else {
                    continue
                }
                found[String(name[range.upperBound..<end]), default: []].append(directory + "/" + name)
            }
        }
        return found.mapValues { $0.sorted() }
    }

    /// Removes those of the run `name`, which is over.
    public func remove(ofRun name: String) {
        for path in byRun()[name] ?? [] {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    private static func folded(_ path: String) -> String {
        path.replacing("/", with: "_").replacing(":", with: "_")
    }

    /// `path` with the links in it followed, as SwiftPM spells it. Its last part may not be there any more.
    private static func resolved(_ path: String) -> String {
        if let whole = realPath(path) {
            return whole
        }
        let url = URL(fileURLWithPath: path)
        return realPath(url.deletingLastPathComponent().path).map { $0 + "/" + url.lastPathComponent } ?? path
    }

    private static func realPath(_ path: String) -> String? {
        guard let pointer = realpath(path, nil) else {
            return nil
        }
        defer { free(pointer) }
        return String(cString: pointer)
    }
}
