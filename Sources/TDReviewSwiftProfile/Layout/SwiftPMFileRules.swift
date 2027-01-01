/// E99 (IN-6, D19): whether SwiftPM builds or processes a file under a source directory by its path
/// alone, with no `exclude:`, `resources:`, `sources:` or plugin declaration, as the convention
/// layout has none to read.
///
/// Mirrors SwiftPM's `TargetSourcesBuilder.computeContents` and `FileRuleDescription` for
/// swiftbuild on macOS (E26): the `swift`, `clang`, `asm`, `modulemap`, `apinotes` and `header`
/// rules (`builtinRules`), the processed resources `xib`, `assetCatalog`, `stringCatalog`, `coredata`
/// and `metal`, `xcprivacyCopied` (SwiftBuild on a Darwin triple; SW-26 on Linux needs the
/// triple-dependent `xcprivacyIgnored` instead), `docc` (ignored), the ignored directory extensions
/// `xcodeproj`, `playground` and `xcworkspace`, dot files, localization (`.lproj`) directories and
/// opaque resource directories. Tools-version gates are not applied. Extensions compare
/// case-sensitively, as SwiftPM's do (`S` and `H` are not `s` and `h`; `X.SWIFT` is not built).
///
/// TD-Review adds the textual-include extensions `inc`, `inl`, `tcc` and `tpp` (`.c.inc`, `.cc.inc`):
/// SwiftPM calls them unhandled, but a C-family source compiles them through `#include`.
enum SwiftPMFileRules {
    /// `builtinRules`: the `swift`, `clang` and `asm` compile rules.
    static let sourceExtensions: Set<String> = ["swift", "c", "m", "mm", "cc", "cpp", "cxx", "s", "S"]

    /// `builtinRules`: the `header`, `modulemap` and `apinotes` rules.
    static let headerExtensions: Set<String> = [
        "h", "hh", "hpp", "h++", "hp", "hxx", "H", "ipp", "def", "modulemap", "apinotes",
    ]

    /// The resources SwiftPM processes without being asked (`xib`, `assetCatalog`, `stringCatalog`,
    /// `coredata`, `metal`, `xcprivacyCopied`); a directory with one of these extensions is opaque.
    static let resourceExtensions: Set<String> = [
        "nib", "xib", "storyboard", "xcassets", "xcstrings", "xcdatamodeld", "xcdatamodel", "xcmappingmodel",
        "metal", "xcprivacy",
    ]

    /// E99: TD-Review's addition beyond SwiftPM's table, files a C-family source `#include`s.
    static let textualIncludeExtensions: Set<String> = ["inc", "inl", "tcc", "tpp"]

    /// `computeContents`' ignored directory extensions, and the `docc` rule (ignored).
    static let ignoredExtensions: Set<String> = ["xcodeproj", "playground", "xcworkspace", "docc"]

    /// SwiftPM's localization directory extension (`Resource.localizationDirectoryExtension`).
    static let localizationExtension = "lproj"

    /// Whether SwiftPM builds or processes the file whose path components below the source or
    /// `Plugins` directory are `components` (the target directory first when there are two or more).
    ///
    /// One top-down pass: a component starting with `.`, or one with an ignored extension, is not
    /// built; a directory with a processed-resource extension is an opaque resource, built whole with
    /// everything inside it, hidden files included. The target directory gets the dot and ignored
    /// checks but is never opaque. Then a file in a `.lproj` directory is a localized resource, and
    /// any other file is built when its extension is a source, header or resource extension, or one
    /// of TD-Review's textual includes.
    static func isBuilt(_ components: ArraySlice<String>) -> Bool {
        guard let file = components.last else {
            return false
        }
        let directories = components.dropLast()
        for (offset, directory) in directories.enumerated() {
            let directoryExtension = pathExtension(of: directory)
            if directory.hasPrefix(".") || ignoredExtensions.contains(directoryExtension) {
                return false
            }
            // SwiftPM never treats the target root as opaque.
            if offset > 0, resourceExtensions.contains(directoryExtension) {
                return true
            }
        }
        let fileExtension = pathExtension(of: file)
        if file.hasPrefix(".") || ignoredExtensions.contains(fileExtension) {
            return false
        }
        if let parent = directories.last, pathExtension(of: parent) == localizationExtension {
            return true
        }
        return sourceExtensions.contains(fileExtension)
            || headerExtensions.contains(fileExtension)
            || resourceExtensions.contains(fileExtension)
            || textualIncludeExtensions.contains(fileExtension)
    }

    /// The text after the last `.` of `name`; `""` when it has none.
    static func pathExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: ".") else {
            return ""
        }
        return String(name[name.index(after: dot)...])
    }
}
