import Foundation

/// Builds Swift Testing event stream lines in the 6.4 shape the M0 probe captured.
enum SyntheticStream {
    static let root = "/work/pkg"
    static let file = "Tests/LibTests/LibTests.swift"

    static func location(line: Int, column: Int, file: String = file) -> String {
        let name = file.split(separator: "/").last.map(String.init) ?? file
        return #"{"fileID":"LibTests/\#(name)","filePath":"\#(root)/\#(file)","line":\#(line),"column":\#(column)}"#
    }

    /// `LibTests.S/name()/LibTests.swift:<line>:6`
    static func id(_ name: String, line: Int, suite: String = "S") -> String {
        "LibTests.\(suite)/\(name)/LibTests.swift:\(line):6"
    }

    static func suite(_ name: String = "S", line: Int = 1) -> String {
        record("test", #""kind":"suite","id":"LibTests.\#(name)","name":"\#(name)","#
            + #""sourceLocation":\#(location(line: line, column: 2))"#)
    }

    static func function(_ name: String, line: Int, suite: String = "S") -> String {
        record("test", #""kind":"function","id":"\#(id(name, line: line, suite: suite))","name":"\#(name)","#
            + #""sourceLocation":\#(location(line: line, column: 6))"#)
    }

    static func event(
        _ kind: String, _ testID: String? = nil, version: String = "6.4.0", since1970: Double? = nil
    ) -> String {
        let test = testID.map { #","testID":"\#($0)""# } ?? ""
        let instant = since1970.map { #","instant":{"absolute":1.5,"since1970":\#($0)}"# } ?? ""
        return record("event", #""kind":"\#(kind)","messages":[]\#(test)\#(instant)"#, version: version)
    }

    static func issue(
        _ testID: String,
        failure: Bool,
        at location: String,
        known: Bool = false,
        message: String = "Expectation failed: x",
        severity: String = "error"
    ) -> String {
        let issue = #"{"isFailure":\#(failure),"isKnown":\#(known),"severity":"\#(severity)","#
            + #""sourceLocation":\#(location)}"#
        let messages = #"[{"symbol":"fail","text":"\#(message)"},{"symbol":"details","text":"x → false"}]"#
        let payload = #""kind":"issueRecorded","testID":"\#(testID)","issue":\#(issue),"messages":\#(messages)"#
        return record("event", payload)
    }

    /// One complete process: records, `runStarted` (at `startedAt`, wall-clock seconds since 1970, when given),
    /// the events, `runEnded` unless `died`.
    static func process(records: [String], events: [String], died: Bool = false, startedAt: Double? = nil) -> [String] {
        records + [event("runStarted", since1970: startedAt)] + events + (died ? [] : [event("runEnded")])
    }

    static func data(_ lines: [String]) -> Data {
        Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    private static func record(_ kind: String, _ payload: String, version: String = "6.4.0") -> String {
        #"{"kind":"\#(kind)","payload":{\#(payload)},"version":"\#(version)"}"#
    }
}
