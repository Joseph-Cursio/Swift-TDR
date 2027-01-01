import Foundation
import SwiftParser
import SwiftSyntax
import TDReviewCore

/// The Swift profile's static `inventory(tree)` operation (§11.1, ID-1).
public enum SwiftTestInventory {
    /// Tests declared in one source file, before collision handling. The file is read as a
    /// whole test target of its own, so its declarations see each other (suite markers on
    /// extensions, XCTest subclasses and extensions: D4, D21); declaration order, then
    /// inherited XCTest identities (SW-7).
    public static func entries(inSource source: String, file: String, module: String) -> [InventoryEntry] {
        ModuleInventory(module: module, files: [(file, Parser.parse(source: source))]).entries
    }

    /// Tests of the SwiftPM package in the directory `root` (``snapshot(ofPackageAt:)``).
    public static func entries(inPackageAt root: URL) throws -> [InventoryEntry] {
        try snapshot(ofPackageAt: root).entries
    }

    /// The full inventory of a package checkout, its test targets read from `Package.swift` without
    /// running it (``PackageCheckout``; D19, D25, D26).
    public static func snapshot(ofPackageAt root: URL) throws -> InventorySnapshot {
        try PackageCheckout(at: root).snapshot()
    }
}
