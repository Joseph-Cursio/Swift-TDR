import Foundation
import Testing

/// One argument of the planted suite (E96): a fixture and one of its variants.
struct PlantedCase: Sendable, CustomTestStringConvertible {
    var fixture: PlantedFixture
    var variant: PlantedVariant

    var testDescription: String {
        "\(fixture.id) / \(variant.name)"
    }

    /// Every variant of every fixture that does (`network: true`) or does not need the network,
    /// sorted by fixture, then in the key's variant order; only the fixtures `TD_REVIEW_PLANTED` names
    /// (comma-separated ids) when it is set.
    static func all(network: Bool) -> [Self] {
        let only = ProcessInfo.processInfo.environment["TD_REVIEW_PLANTED"].map { value in
            Set(value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        }
        return PlantedFixture.all()
            .filter { $0.expectation.needsNetwork == network && (only?.contains($0.id) ?? true) }
            .flatMap { fixture in fixture.expectation.variants.map { Self(fixture: fixture, variant: $0) } }
    }
}
