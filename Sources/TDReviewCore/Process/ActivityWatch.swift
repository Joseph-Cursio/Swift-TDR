import Foundation

/// E16, E110: the sizes of the files whose growth counts as a supervised command's activity: fixed paths,
/// and the files an `ActivityDirectory` holds when it is looked at.
struct ActivityWatch {
    private let paths: [String]
    private let directories: [ActivityDirectory]
    private var sizes: [Int]
    private var directoryFiles: [String: Int] = [:]

    init(paths: [String], directories: [ActivityDirectory] = []) {
        self.paths = paths
        self.directories = directories
        self.sizes = Array(repeating: -1, count: paths.count)
    }

    /// Whether any file changed size, or a directory's file appeared or went, since the last call.
    mutating func changed() -> Bool {
        let current = paths.map(Self.size)
        let files = Dictionary(directories.flatMap(Self.files).map { ($0, Self.size($0)) }) { first, _ in first }
        defer {
            sizes = current
            directoryFiles = files
        }
        return current != sizes || files != directoryFiles
    }

    private static func size(_ path: String) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    }

    /// Every entry (files and directories) under `directory`'s matching subdirectories.
    private static func files(_ directory: ActivityDirectory) -> [String] {
        let manager = FileManager.default
        let names = (try? manager.contentsOfDirectory(atPath: directory.root)) ?? []
        return names.filter { $0.hasPrefix(directory.subdirectoryPrefix) }.flatMap { name -> [String] in
            let subdirectory = URL(fileURLWithPath: directory.root).appendingPathComponent(name)
            guard let enumerator = manager.enumerator(atPath: subdirectory.path) else { return [] }
            return enumerator.compactMap { $0 as? String }.map { subdirectory.appendingPathComponent($0).path }
        }
    }
}
