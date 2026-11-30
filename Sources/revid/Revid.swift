import ArgumentParser

@main
struct Revid: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "revid",
        abstract: """
            Test-Driven Review: what behaviour moved between old and new code, \
            and how far the tests can be trusted.
            """,
        version: "0.1.0-dev",
        subcommands: [InventoryCommand.self]
    )
}
