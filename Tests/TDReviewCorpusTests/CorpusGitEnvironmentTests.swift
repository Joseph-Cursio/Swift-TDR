import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("The corpus's git: no prompts, no injected configuration, only https (E107)")
struct CorpusGitEnvironmentTests {
    @Test("A child's environment drops the removed variables and prefixed families, then adds the pinned ones")
    func childEnvironment() {
        let runner = CorpusGit.processRunner
        let inherited = [
            "PATH": "/usr/bin", "GIT_DIR": "/elsewhere/.git", "GIT_ASKPASS": "/usr/local/bin/askpass",
            "SSH_ASKPASS": "/usr/local/bin/askpass", "GIT_SSH": "/usr/local/bin/ssh-wrapper",
            "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "core.sshCommand", "GIT_CONFIG_VALUE_0": "evil",
            "GIT_CONFIG_PARAMETERS": "'protocol.allow'='always'", "GIT_ALLOW_PROTOCOL": "file:ext",
            "GIT_CONFIG_GLOBAL": "/Users/someone/.gitconfig-work", "GIT_CONFIG_SYSTEM": "/etc/other",
            "GIT_CEILING_DIRECTORIES": "/Users", "GIT_SHALLOW_FILE": "/tmp/shallow", "GIT_SSL_NO_VERIFY": "1",
            "GIT_REPLACE_REF_BASE": "refs/other/", "GIT_TEMPLATE_DIR": "/tmp/templates",
            "GIT_LITERAL_PATHSPECS": "1", "GIT_GLOB_PATHSPECS": "1", "GIT_NOGLOB_PATHSPECS": "1",
            "GIT_ICASE_PATHSPECS": "1",
        ]
        let removed = [
            "GIT_DIR", "GIT_ASKPASS", "SSH_ASKPASS", "GIT_SSH", "GIT_CONFIG_COUNT", "GIT_CONFIG_KEY_0",
            "GIT_CONFIG_VALUE_0", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_SYSTEM", "GIT_CEILING_DIRECTORIES",
            "GIT_SHALLOW_FILE", "GIT_SSL_NO_VERIFY", "GIT_REPLACE_REF_BASE", "GIT_TEMPLATE_DIR",
            "GIT_LITERAL_PATHSPECS", "GIT_GLOB_PATHSPECS", "GIT_NOGLOB_PATHSPECS", "GIT_ICASE_PATHSPECS",
        ]
        let child = runner.childEnvironment(inherited: inherited, environment: CorpusGit.pinnedEnvironment)
        #expect(child["PATH"] == "/usr/bin")
        for name in removed {
            #expect(child[name] == nil, "\(name) is inherited")
        }
        #expect(child["GIT_ALLOW_PROTOCOL"] == "https")
        #expect(child["GIT_TERMINAL_PROMPT"] == "0")
        #expect(child["SSH_ASKPASS_REQUIRE"] == "never")
        #expect(child["GIT_SSH_COMMAND"] == "ssh -o BatchMode=yes")
        #expect(child["GIT_CONFIG_GLOBAL"] == "/dev/null")
        #expect(child["GIT_CONFIG_NOSYSTEM"] == "1")
        #expect(child["GIT_NO_REPLACE_OBJECTS"] == "1")
    }

    @Test("Production git ignores the user's global configuration: a global insteadOf rewrites nothing")
    func globalConfigurationIgnored() throws {
        let repository = try CorpusGitFixture()
        defer { repository.remove() }
        let home = repository.root.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let global = home.appendingPathComponent(".gitconfig")
        try Data("[url \"git@example.invalid:\"]\n\tinsteadOf = https://example.invalid/\n".utf8).write(to: global)
        let url = { (git: CorpusGit) in
            let arguments = ["ls-remote", "--get-url", "https://example.invalid/x.git"]
            return String(bytes: try git.checked(arguments, in: repository.path), encoding: .utf8)?
                .trimmingCharacters(in: .newlines)
        }
        let user = ["HOME": home.path, "XDG_CONFIG_HOME": home.path]
        let isolated = CorpusGit(extraConfiguration: [], extraEnvironment: user)
        #expect(try url(isolated) == "https://example.invalid/x.git")
        let honouring = CorpusGit(
            extraConfiguration: [], extraEnvironment: user.merging(["GIT_CONFIG_GLOBAL": global.path]) { $1 }
        )
        #expect(try url(honouring) == "git@example.invalid:x.git")
    }

    @Test("Every call carries no askpass, no credential helper, and protocol.allow=never with https allowed")
    func pinnedConfiguration() throws {
        let repository = try CorpusGitFixture()
        defer { repository.remove() }
        let git = CorpusGitFixture.productionGit
        let value = { (key: String) in
            String(bytes: try git.run(["config", "--get", key], in: repository.path).stdout, encoding: .utf8)?
                .trimmingCharacters(in: .newlines)
        }
        #expect(try value("protocol.allow") == "never")
        #expect(try value("protocol.https.allow") == "always")
        #expect(try value("core.askPass")?.isEmpty == true)
        #expect(try value("credential.helper")?.isEmpty == true)
        #expect(try value("core.hooksPath") == "/dev/null")
        #expect(git.allowedSchemes == ["https"])
        #expect(CorpusGit().allowedSchemes == ["https"])
    }
}
