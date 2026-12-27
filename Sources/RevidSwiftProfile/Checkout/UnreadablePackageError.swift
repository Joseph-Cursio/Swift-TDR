import Foundation

/// The directory `revid inventory` was given is no package: it has neither `Package.swift` nor `Tests/`.
struct UnreadablePackageError: LocalizedError, Hashable {
    var errorDescription: String? { "it has no Package.swift and no Tests directory." }
}
