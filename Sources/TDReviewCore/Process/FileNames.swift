#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// What is in a folder that may have very many entries, as the temporary directory of a developer's Mac does.
public enum FileNames {
    /// The names in `folder`, in no order; none if it can't be read.
    ///
    /// E157: Foundation took 6 to 16 s for a folder with 212,000 entries, and the system's own call at most 0.5 s.
    public static func all(in folder: String) -> [String] {
        guard let stream = opendir(folder) else {
            return []
        }
        defer { closedir(stream) }
        var names: [String] = []
        while let entry = readdir(stream) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) { field in
                String(cString: UnsafeRawPointer(field).assumingMemoryBound(to: CChar.self))
            }
            if name != ".", name != ".." {
                names.append(name)
            }
        }
        return names
    }
}
