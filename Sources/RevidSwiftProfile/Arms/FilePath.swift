import Foundation

/// Path joining without `NSString`.
enum FilePath {
    /// `base/component`, or `base` when `component` is empty.
    static func join(_ base: String, _ component: String) -> String {
        guard !component.isEmpty else { return base }
        return URL(fileURLWithPath: base).appendingPathComponent(component).path
    }

    static func parent(_ path: String) -> String {
        URL(fileURLWithPath: path).deletingLastPathComponent().path
    }
}
