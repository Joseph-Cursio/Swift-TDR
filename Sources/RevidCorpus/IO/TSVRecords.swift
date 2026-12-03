/// Tab-separated text read as spreadsheets write it: records end at a line feed (a carriage return
/// before it is dropped), fields at a tab, and a field that starts with `"` is quoted, running to the
/// next `"` that is not doubled, with `""` read as one `"` and tabs and line breaks inside it kept as
/// content (a carriage return before a line feed dropped). Excel, Numbers and LibreOffice quote a cell
/// holding a line break, a tab or a quote that way. Text after a closing quote, up to the field's end,
/// is kept as written. Work is done by Unicode scalar, since a `String` reads `"\r\n"` as one
/// `Character`.
struct TSVRecords {
    private var records: [[String]] = []
    private var record: [String] = []
    private var field = String.UnicodeScalarView()
    private var quoted = false
    private var atFieldStart = true

    /// The records of `text`, each a list of fields; a record that is one empty field (an empty line)
    /// is left out. A quoted field still open at the end of the text throws
    /// ``CorpusError/invalidInput(_:)`` naming `path`, never a silently truncated record.
    static func parse(_ text: String, path: String) throws -> [[String]] {
        var reader = Self()
        var scalars = text.unicodeScalars.makeIterator()
        var pending = scalars.next()
        while let scalar = pending {
            pending = scalars.next()
            if reader.read(scalar, next: pending) {
                pending = scalars.next()
            }
        }
        guard !reader.quoted else {
            throw CorpusError.invalidInput(
                "\(path) ends inside a quoted field (a \" with no closing \"); fix the sheet so its key columns can "
                    + "be kept"
            )
        }
        if !reader.record.isEmpty || !reader.field.isEmpty {
            reader.endRecord()
        }
        return reader.records
    }

    /// Reads `scalar`, with `next` the scalar after it; returns whether `next` was consumed too (the
    /// second quote of a doubled one).
    private mutating func read(_ scalar: Unicode.Scalar, next: Unicode.Scalar?) -> Bool {
        if quoted {
            return readQuoted(scalar, next: next)
        }
        switch scalar {
        case "\"" where atFieldStart:
            quoted = true
            atFieldStart = false

        case "\t":
            endField()

        case "\r" where next == "\n":
            break

        case "\n":
            endRecord()

        default:
            field.append(scalar)
            atFieldStart = false
        }
        return false
    }

    /// Reads `scalar` inside a quoted field.
    private mutating func readQuoted(_ scalar: Unicode.Scalar, next: Unicode.Scalar?) -> Bool {
        guard scalar == "\"" else {
            if scalar != "\r" || next != "\n" {
                field.append(scalar)
            }
            return false
        }
        guard next == "\"" else {
            quoted = false
            return false
        }
        field.append("\"")
        return true
    }

    private mutating func endField() {
        record.append(String(field))
        field = String.UnicodeScalarView()
        atFieldStart = true
    }

    private mutating func endRecord() {
        endField()
        if record != [""] {
            records.append(record)
        }
        record = []
    }
}
