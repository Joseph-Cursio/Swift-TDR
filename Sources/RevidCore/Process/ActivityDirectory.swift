/// E110: a directory whose files' growth counts as a supervised command's activity, for a command that
/// writes its progress to files it names only while it runs. The entries watched (files and directories) are
/// those under each subdirectory of `root` whose name starts with `subdirectoryPrefix`, at any depth.
public struct ActivityDirectory: Hashable, Sendable {
    public var root: String
    public var subdirectoryPrefix: String

    public init(root: String, subdirectoryPrefix: String) {
        self.root = root
        self.subdirectoryPrefix = subdirectoryPrefix
    }
}
