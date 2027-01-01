import Foundation

/// D22: how TD-Review spells a path git prints as raw bytes.
///
/// Valid UTF-8 is used as is. Otherwise, like git's `core.quotePath`, every byte that is not
/// part of a valid UTF-8 sequence becomes a three-digit octal escape (`\376`) and a backslash
/// becomes `\\`, while valid sequences stay readable. Escaping the backslash too makes the
/// spelling one-to-one, so two paths that are not UTF-8 never share a spelling.
public enum PathSpelling {
    /// The spelling of `bytes` and whether they are valid UTF-8.
    public static func spell(_ bytes: some Collection<UInt8>) -> (text: String, isValidUTF8: Bool) {
        if let text = String(bytes: bytes, encoding: .utf8) {
            return (text, true)
        }
        return (escaped(Array(bytes)), false)
    }

    /// `bytes` with each invalid byte as `\ooo` and each backslash as `\\`.
    static func escaped(_ bytes: [UInt8]) -> String {
        var text = ""
        var index = 0
        while index < bytes.count {
            let length = validSequenceLength(bytes, at: index)
            guard length > 0 else {
                text += "\\" + octal(bytes[index])
                index += 1
                continue
            }
            // A well-formed sequence by construction, so it always decodes.
            let scalarText = String(bytes: bytes[index..<(index + length)], encoding: .utf8) ?? ""
            text += scalarText == "\\" ? "\\\\" : scalarText
            index += length
        }
        return text
    }

    /// Continuation bytes of a UTF-8 sequence.
    private static let continuation: ClosedRange<UInt8> = 0x80...0xBF

    /// The length of the well-formed UTF-8 sequence starting at `index` (Unicode Table 3-7),
    /// or 0 when the byte there does not start one.
    private static func validSequenceLength(_ bytes: [UInt8], at index: Int) -> Int {
        guard let (length, secondRange) = shape(ofLead: bytes[index]) else { return 0 }
        guard length > 1 else { return 1 }
        guard index + length <= bytes.count, secondRange.contains(bytes[index + 1]) else { return 0 }
        for offset in 2..<length where !continuation.contains(bytes[index + offset]) {
            return 0
        }
        return length
    }

    /// The sequence length a lead byte announces and the range its second byte must fall in;
    /// `nil` for a byte that cannot start a well-formed sequence.
    private static func shape(ofLead lead: UInt8) -> (length: Int, second: ClosedRange<UInt8>)? {
        switch lead {
        case 0x00...0x7F: (1, continuation)
        case 0xC2...0xDF: (2, continuation)
        case 0xE0: (3, 0xA0...0xBF)
        case 0xE1...0xEC, 0xEE...0xEF: (3, continuation)
        case 0xED: (3, 0x80...0x9F)
        case 0xF0: (4, 0x90...0xBF)
        case 0xF1...0xF3: (4, continuation)
        case 0xF4: (4, 0x80...0x8F)
        default: nil
        }
    }

    /// `byte` as exactly three octal digits.
    private static func octal(_ byte: UInt8) -> String {
        let digits = String(byte, radix: 8)
        return String(repeating: "0", count: 3 - digits.count) + digits
    }
}
