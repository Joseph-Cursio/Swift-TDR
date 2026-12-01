import Foundation

/// Parses `git cat-file --batch` output: `<sha> blob <size>\n<bytes>\n` per object.
enum CatFileBatchParser {
    /// The blobs in `data`, keyed by the SHA in each header.
    static func parse(_ data: Data, command: [String]) throws -> [String: Data] {
        var result: [String: Data] = [:]
        var index = data.startIndex
        while index < data.endIndex {
            guard let newline = data[index...].firstIndex(of: UInt8(ascii: "\n")) else {
                throw GitError(command: command, exitStatus: 0, stderr: "truncated cat-file header")
            }
            let header = try GitProcess.text(data[index..<newline], command: command)
            let fields = header.split(separator: " ")
            guard fields.count == 3, fields[1] == "blob", let size = Int(fields[2]), size >= 0 else {
                throw GitError(command: command, exitStatus: 0, stderr: "cat-file could not read object: \(header)")
            }
            let start = data.index(after: newline)
            guard data.distance(from: start, to: data.endIndex) >= size + 1 else {
                throw GitError(command: command, exitStatus: 0, stderr: "truncated cat-file object: \(header)")
            }
            let end = data.index(start, offsetBy: size)
            result[String(fields[0])] = Data(data[start..<end])
            index = data.index(after: end)
        }
        return result
    }
}
