/// D22: decodes bytes as UTF-8, replacing each invalid sequence with U+FFFD, for paths git
/// prints that need not be UTF-8.
enum LossyUTF8 {
    /// `bytes` as text, with U+FFFD for every byte sequence that is not valid UTF-8.
    static func decode(_ bytes: some Sequence<UInt8>) -> String {
        var scalars = String.UnicodeScalarView()
        var decoder = UTF8()
        var iterator = bytes.makeIterator()
        while true {
            switch decoder.decode(&iterator) {
            case let .scalarValue(scalar):
                scalars.append(scalar)

            case .error:
                scalars.append("\u{FFFD}")

            case .emptyInput:
                return String(scalars)
            }
        }
    }
}
