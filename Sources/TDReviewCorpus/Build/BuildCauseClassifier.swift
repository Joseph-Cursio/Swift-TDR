import Foundation

/// §16 M0's buildability cause for one side, from what TD-Review's report says about it: ordered rules,
/// the first rule that matches any line wins, and the line it matched is the evidence.
///
/// 1. `cutoff-failed`: TD-Review's own EX-10 disclosure for the side says the cutoff "could not be met"
///    (E81: the pins resolved, some newer than the merge day).
/// 2. `dependency-resolution`: SwiftPM's resolution and fetch errors ("Dependencies could not be
///    resolved", "Failed to clone repository", "Could not resolve host", a binary target's archive
///    that does not download, ...).
/// 3. `platform`: a module the macOS SDK lacks (`no such module 'UIKit'`, or the Swift Build
///    system's `unable to resolve module dependency: 'UIKit'`; `Glibc`, ...), a known UIKit type a
///    target names outside a platform condition (`cannot find type 'UIImage' in scope`), a binary
///    framework with no macOS slice, an API marked unavailable on or newer than the platform, a
///    dependency's higher platform requirement, or a missing SDK.
/// 4. `compiler-or-language`: a compiler diagnostic TD-Review located (`build_diagnostics`, a repaired
///    file's diagnostics), a log line `path:line:col: error:`, TD-Review's "<path> does not build", or a
///    tools-version, language-version or invalid-manifest error. docs/m0-real-repo-run.md's cases
///    read here: a region-isolation `sending` error, and `treatAllWarnings(as:)` unavailable to an
///    older PackageDescription (a located error in `Package.swift`).
/// 5. `cutoff-failed`: TD-Review's disclosure says the side has no `Package.resolved` and the cutoff was
///    "not applied" because `swift package resolve` failed on the cutoff pins (§16 M0's "no
///    Package.resolved and the cutoff fails"). The build then resolves the same manifest itself, so
///    that failure is usually one the build's own SwiftPM error names (a package that cannot be
///    accessed, a host, a version): it decides the side only when no build line names a cause; a named
///    one reads `dependency-resolution` (or `platform`, `compiler-or-language`).
/// 6. `other`: anything else (a link failure, an unlocated SwiftPM error no pattern names, a stopped
///    build), with the first located diagnostic, unlocated error, detail or `error:` log line as
///    evidence. A cutoff "not applied" because the first, unbounded `swift package resolve` failed is
///    never a cutoff cause on a side that did not build: no pin was read, so no cutoff was attempted
///    (two of tuning-1's three such sides had no manifest). Its disclosure is the evidence only when
///    the side has no other line.
public enum BuildCauseClassifier {
    /// Modules a macOS build does not have.
    static let foreignModules = [
        "UIKit", "WatchKit", "TVUIKit", "CarPlay", "ARKit", "MessageUI", "Glibc", "Musl", "Bionic", "Android",
        "WinSDK", "ucrt", "CRT", "FoundationNetworking", "FoundationXML", "MobileCoreServices",
    ]

    /// UIKit (and iOS SwiftUI bridging) types a macOS build does not have, matched case-sensitively and
    /// by whole name: a package's own `UITheme`, or a local `uiState`, is not a platform gap.
    static let uiKitTypes = [
        "UIApplication", "UIBezierPath", "UIButton", "UICollectionView", "UIColor", "UIDevice", "UIEdgeInsets",
        "UIFont", "UIGestureRecognizer", "UIGraphicsImageRenderer", "UIHostingController", "UIImage",
        "UIImageView", "UIImpactFeedbackGenerator", "UILabel", "UINavigationController", "UIPasteboard",
        "UIResponder", "UIScreen", "UIScrollView", "UIStackView", "UITableView", "UITextField", "UITextView",
        "UITraitCollection", "UIView", "UIViewController", "UIViewControllerRepresentable", "UIViewRepresentable",
        "UIWindow",
    ]

    /// E81's unmet cutoff: the first rule.
    static let cutoffUnmet = BuildCauseRule(cause: .cutoffFailed, lines: .disclosures, patterns: [
        #"cutoff \S+ could not be met"#,
    ])

    /// A cutoff not applied because SwiftPM refused the cutoff pins: the last named rule.
    static let cutoffNotApplied = BuildCauseRule(cause: .cutoffFailed, lines: .disclosures, patterns: [
        #"has no Package\.resolved; cutoff \S+ not applied: swift package resolve failed on the cutoff pins"#,
    ])

    /// Any cutoff not applied for want of a `Package.resolved`, the first, unbounded resolve's failure
    /// included: a side that built is not resolved per EX-10 either way (E81).
    static let anyCutoffNotApplied = BuildCauseRule(cause: .cutoffFailed, lines: .disclosures, patterns: [
        #"has no Package\.resolved; cutoff \S+ not applied"#,
    ])

    /// The rules, in order.
    public static let rules: [BuildCauseRule] = [
        cutoffUnmet,
        BuildCauseRule(cause: .dependencyResolution, lines: .build, patterns: [
            "dependencies could not be resolved",
            "failed to resolve dependencies",
            "failed to clone repository",
            "couldn['’]t (get the list of tags|fetch)",
            "could not resolve host",
            #"unable to access 'https?://"#,
            "repository( .*)? not found",
            "is required using (a|two different) .*requirement",
            "the package at '.*' cannot be accessed",
            "no versions of '.*' match",
            "product '.*' required by package '.*' target '.*' not found",
            "unknown package '",
            "failed downloading '.*' which is required by binary target",
        ]),
        BuildCauseRule(cause: .platform, lines: .build, patterns: [
            "(no such module|unable to resolve module dependency:) '(" + foreignModules.joined(separator: "|") + ")'",
            "cannot find (type )?'(?-i:" + uiKitTypes.joined(separator: "|") + ")' in scope",
            "while building for macOS, no library for this platform was found",
            "is unavailable in (macOS|Mac Catalyst)",
            "is only available in (macOS|iOS|tvOS|watchOS|visionOS|Mac Catalyst)",
            "requires macos .* but depends on the product",
            "requires minimum platform version",
            "unable to find (sdk|utility)",
            "sdk .* cannot be located",
            "xcrun: error",
        ]),
        BuildCauseRule(cause: .compilerOrLanguage, lines: .build, patterns: [
            #"^\S.*:\d+:(\d+:)? error: "#,
            " does not build$",
            "swift tools version",
            "swift-tools-version",
            "swift language version",
            "Invalid manifest",
        ], everyDiagnostic: true),
        cutoffNotApplied,
    ]

    /// The cause of a side that did not build, or that compile repair changed: the first rule that
    /// matches, else `other` with the first line there is.
    public static func classify(_ evidence: BuildSideEvidence) -> BuildCauseReading {
        for rule in rules {
            if let line = rule.firstMatch(in: evidence) {
                return BuildCauseReading(cause: rule.cause, evidence: EvidenceScrubber.scrub(line))
            }
        }
        let errorLine = evidence.log.first { $0.range(of: "error:", options: .caseInsensitive) != nil }
        let line = evidence.diagnostics.first ?? evidence.unlocated.first ?? evidence.details.first ?? errorLine
            ?? evidence.log.last ?? anyCutoffNotApplied.firstMatch(in: evidence)
        return BuildCauseReading(cause: .other, evidence: line.map(EvidenceScrubber.scrub))
    }

    /// The cause of a side that built without repair: `cutoff-failed` when TD-Review disclosed that the
    /// cutoff could not be met or was not applied, whatever resolve failed (E81 counts the case as a
    /// cause: the side's dependencies were not resolved per EX-10), else none.
    public static func cutoffReading(_ disclosures: [String]) -> BuildCauseReading? {
        let evidence = BuildSideEvidence(disclosures: disclosures)
        for rule in [cutoffUnmet, anyCutoffNotApplied] {
            if let line = rule.firstMatch(in: evidence) {
                return BuildCauseReading(cause: rule.cause, evidence: EvidenceScrubber.scrub(line))
            }
        }
        return nil
    }
}
