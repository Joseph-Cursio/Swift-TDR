import Foundation

/// E16: the sizes of the files whose growth counts as a supervised command's activity.
struct ActivityWatch {
    private let paths: [String]
    private var sizes: [Int]

    init(paths: [String]) {
        self.paths = paths
        self.sizes = Array(repeating: -1, count: paths.count)
    }

    /// Whether any file changed size since the last call.
    mutating func changed() -> Bool {
        let current = paths.map { path in
            (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        }
        defer { sizes = current }
        return current != sizes
    }
}
