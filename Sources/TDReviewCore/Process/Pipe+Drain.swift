import Foundation

public extension Pipe {
    /// E108: reads the pipe to its end, then closes its read end. Foundation leaves the read
    /// handle in an autorelease pool that TD-Review's threads never drain, so a handle only dropped
    /// keeps its descriptor open for the rest of the run: each captured command leaked one, and
    /// `ProcessSession`'s scan captures `ps` every second.
    func readToEndAndClose() -> Data {
        let handle = fileHandleForReading
        let data = handle.readDataToEndOfFile()
        try? handle.close()
        return data
    }
}
