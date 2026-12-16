import Foundation

/// E112: one backtrace or plain stack trace in a Linux console.
struct CorelibsDump: Hashable {
    /// A plain stack trace, which the runtime prints after a trap's message with its backtracer off.
    static let stackHeading = "Current stack trace:"
    /// A backtrace's first lines: the second names a trap the compiler inlined, such as an overflow's.
    private static let headings = ["*** Program crashed: ", "*** Swift runtime failure: "]

    /// The signal or `Fatal error:` line before it, or its heading.
    var start: Int
    /// ``isHeading(_:)``'s line, or `Current stack trace:`.
    var heading: Int
    /// Its last line.
    var end: Int
    /// The test process's, not a child's. A backtrace names its program in its list of images and, cut to 15
    /// bytes, as the main thread; a stack trace in its frames.
    var isOwn: Bool
    /// The number on the signal line before it.
    var signal: Int?
    var isStackTrace = false
    /// A stack trace of an error the runtime itself found, such as a read of a destroyed `unowned` reference. It
    /// ends the process by `abort()`, where a trap does not.
    var isRuntimesError = false
    /// The lines of a stack trace that are not its own: what the test printed landed there.
    var printed: [Int] = []
    /// Its end was printed; SwiftPM can drop a piece of it.
    var isWhole = true

    /// It can follow text printed without a line end.
    static func isHeading(_ line: some StringProtocol) -> Bool {
        if line.hasPrefix("*** ") { return headings.contains { line.hasPrefix($0) } }
        return line.hasSuffix(" ***") && headings.contains { line.contains($0) }
    }

    /// A trap's message, or the runtime's own error. A register that points at the message shows its first 16
    /// bytes, `Fatal error: Att`, in a backtrace.
    static func isTrap(_ line: some StringProtocol) -> Bool {
        line.contains("Fatal error: ")
            && line.range(of: "^ *[a-z0-9]+ 0x[0-9a-f]{16}  ", options: .regularExpression) == nil
    }

    /// It can be the account of a process that died of `signal`: only a trap or the runtime's own error leaves a
    /// plain stack trace.
    func reports(_ signal: Int) -> Bool {
        guard isStackTrace else { return self.signal.map { $0 == signal } ?? true }
        return isRuntimesError ? signal == CorelibsOutputEnd.abort : CorelibsOutputEnd.traps.contains(signal)
    }
}
