/// `td-review pr --format json` printed something the planted harness cannot read (E96).
enum PlantedReportError: Error {
    case notAnObject
}
