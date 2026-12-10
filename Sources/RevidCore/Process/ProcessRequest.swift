/// One command to run under supervision (EX-9, NFR-5).
public struct ProcessRequest: Hashable, Sendable {
    /// An absolute path, or a name looked up on the request's `PATH`.
    public var executable: String
    public var arguments: [String]
    /// The whole environment the process gets: nothing is inherited implicitly.
    public var environment: [String: String]
    public var directory: String
    /// Standard output and standard error both go to this file.
    public var logPath: String
    /// The watchdog: seconds without activity (new output, growth of an activity file, or a
    /// change in the session's processes) after which the process's descendants are killed
    /// (`nil`: no watchdog).
    public var inactivityTimeout: Double?
    /// Files whose growth also counts as activity (E16).
    public var activityPaths: [String]
    /// Directories whose files' growth also counts as activity (E110): files a command names only
    /// while it runs.
    public var activityDirectories: [ActivityDirectory]

    public init(
        executable: String,
        arguments: [String],
        environment: [String: String],
        directory: String,
        logPath: String,
        inactivityTimeout: Double?,
        activityPaths: [String] = [],
        activityDirectories: [ActivityDirectory] = []
    ) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.directory = directory
        self.logPath = logPath
        self.inactivityTimeout = inactivityTimeout
        self.activityPaths = activityPaths
        self.activityDirectories = activityDirectories
    }
}
