/// D12: a quick look at a file's text for a declaration of a name, so that only files that may have one are parsed. It
/// can say yes for a file that has none.
enum DeclarationSearch {
    private static let keywords = [
        "func", "var", "let", "case", "struct", "class", "enum", "actor", "protocol", "typealias",
    ].map { Array($0.utf8) }

    /// Whether `name` follows a keyword that declares it somewhere in `text`, or a comma in a list of cases or
    /// variables.
    static func mayDeclare(_ name: String, in text: String) -> Bool {
        var searched = text
        let wanted = Array(name.utf8)
        return searched.withUTF8 { bytes in
            guard let first = wanted.first, bytes.count >= wanted.count else {
                return false
            }
            return (0...(bytes.count - wanted.count)).contains { start in
                bytes[start] == first && isWord(wanted, at: start, in: bytes) && isDeclared(at: start, in: bytes)
            }
        }
    }

    private static func isWord(_ name: [UInt8], at start: Int, in bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        let end = start + name.count
        return (start == 0 || !isIdentifier(bytes[start - 1])) && (end == bytes.count || !isIdentifier(bytes[end]))
            && name.indices.allSatisfy { bytes[start + $0] == name[$0] }
    }

    private static func isDeclared(at start: Int, in bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        var end = start
        while end > 0, isSpace(bytes[end - 1]) || bytes[end - 1] == UInt8(ascii: "`") {
            end -= 1
        }
        guard end > 0 else {
            return false
        }
        if bytes[end - 1] == UInt8(ascii: ",") {
            // `case a, b`, or a list whose lines each start with a name.
            let line = bytes[..<start].lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? 0
            return line >= end || words(in: bytes[line..<end]).contains(where: keywords.contains)
        }
        var word = end
        while word > 0, isIdentifier(bytes[word - 1]) {
            word -= 1
        }
        return keywords.contains { $0.elementsEqual(bytes[word..<end]) }
    }

    private static func words(in bytes: Slice<UnsafeBufferPointer<UInt8>>) -> [[UInt8]] {
        bytes.split { !isIdentifier($0) }.map(Array.init)
    }

    private static func isIdentifier(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), 0x80...:
            true

        default:
            false
        }
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || (0x09...0x0D).contains(byte)
    }
}
