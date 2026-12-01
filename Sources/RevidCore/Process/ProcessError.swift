import Foundation

/// A supervised process could not be started.
public struct ProcessError: Error, Equatable, LocalizedError {
    public var command: String
    public var reason: String

    public init(command: String, reason: String) {
        self.command = command
        self.reason = reason
    }

    public var errorDescription: String? { "could not run \(command): \(reason)" }
}
