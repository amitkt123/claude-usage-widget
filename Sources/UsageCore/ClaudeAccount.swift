import Foundation

/// The claude.ai account Claude Code is logged in with.
public struct ClaudeAccount: Equatable, Sendable {
    public let id: String
    public let email: String?

    public init(id: String, email: String?) {
        self.id = id
        self.email = email
    }
}

/// Reads the logged-in account from Claude Code's `~/.claude.json`
/// (`oauthAccount.accountUuid`), the same id the feed script files limits under.
public enum AccountDecoder {
    /// nil when nobody is logged in. Throws when the data isn't JSON, such as a
    /// file read while Claude Code was still writing it.
    public static func decode(_ data: Data) throws -> ClaudeAccount? {
        let file = try JSONDecoder().decode(ConfigDTO.self, from: data)
        guard let account = file.oauthAccount, let id = account.accountUuid, !id.isEmpty else { return nil }
        return ClaudeAccount(id: id, email: account.emailAddress)
    }
}

private struct ConfigDTO: Decodable {
    let oauthAccount: OAuthAccountDTO?
}

private struct OAuthAccountDTO: Decodable {
    let accountUuid: String?
    let emailAddress: String?
}
