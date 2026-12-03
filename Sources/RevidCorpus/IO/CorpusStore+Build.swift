import Foundation

/// A draw's `build.json` and `build-timing.json`.
public extension CorpusStore {
    /// `draws/<name>/build.json`, or nil when the draw has not been built.
    func readBuild(_ name: String) throws -> BuildDocument? {
        let url = drawFile(name, "build.json")
        guard exists(url) else {
            return nil
        }
        return try readJSON(BuildDocument.self, from: url)
    }

    /// Writes `draws/<name>/build.json`.
    func writeBuild(_ build: BuildDocument) throws {
        try writeJSON(build, to: drawFile(build.name, "build.json"))
    }

    /// `draws/<name>/build-timing.json`, or nil when there is none.
    func readBuildTiming(_ name: String) throws -> BuildTimingDocument? {
        let url = drawFile(name, "build-timing.json")
        guard exists(url) else {
            return nil
        }
        return try readJSON(BuildTimingDocument.self, from: url)
    }

    /// Writes `draws/<name>/build-timing.json`.
    func writeBuildTiming(_ timing: BuildTimingDocument) throws {
        try writeJSON(timing, to: drawFile(timing.name, "build-timing.json"))
    }
}
