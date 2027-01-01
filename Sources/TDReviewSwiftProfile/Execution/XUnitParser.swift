import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Reads the `<testcase>` elements of SwiftPM's `--xunit-output` file (SW-3).
final class XUnitParser: NSObject, XMLParserDelegate {
    private var cases: [XUnitTestCase] = []
    private var current: XUnitTestCase?
    /// Elements read and elements still open: Linux's `XMLParser` accepts a file cut off inside them (E112).
    private var elements = 0
    private var open = 0

    /// The test cases in file order, or `nil` if the XML does not parse or ends early.
    static func testCases(in data: Data) -> [XUnitTestCase]? {
        let delegate = XUnitParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        return parser.parse() && delegate.elements > 0 && delegate.open == 0 ? delegate.cases : nil
    }

    func parser(
        _: XMLParser,
        didStartElement elementName: String,
        namespaceURI _: String?,
        qualifiedName _: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        elements += 1
        open += 1
        switch elementName {
        case "testcase":
            current = XUnitTestCase(classname: attributeDict["classname"] ?? "", name: attributeDict["name"] ?? "")

        case "failure", "error":
            current?.failureMessages.append(attributeDict["message"] ?? "")

        case "skipped":
            current?.skipped = true

        default:
            break
        }
    }

    func parser(_: XMLParser, didEndElement elementName: String, namespaceURI _: String?, qualifiedName _: String?) {
        open -= 1
        if elementName == "testcase", let finished = current {
            cases.append(finished)
            current = nil
        }
    }
}
