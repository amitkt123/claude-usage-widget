import Foundation
import Testing
@testable import UsageCore

@Test func readsLoggedInAccount() throws {
    let json = #"{"numStartups":3,"projects":{"/x":{"allowedTools":[]}},"oauthAccount":{"accountUuid":"acct-a","emailAddress":"a@example.com","displayName":"A"}}"#
    let account = try AccountDecoder.decode(Data(json.utf8))
    #expect(account == ClaudeAccount(id: "acct-a", email: "a@example.com"))
}

@Test func accountWithoutEmailStillCounts() throws {
    let json = #"{"oauthAccount":{"accountUuid":"acct-a"}}"#
    #expect(try AccountDecoder.decode(Data(json.utf8)) == ClaudeAccount(id: "acct-a", email: nil))
}

@Test func loggedOutIsNil() throws {
    #expect(try AccountDecoder.decode(Data(#"{"numStartups":3}"#.utf8)) == nil)
    #expect(try AccountDecoder.decode(Data(#"{"oauthAccount":null}"#.utf8)) == nil)
    #expect(try AccountDecoder.decode(Data(#"{"oauthAccount":{"accountUuid":""}}"#.utf8)) == nil)
}

/// Claude Code rewrites the file often; a read caught halfway must not count as logged out.
@Test func halfWrittenFileThrows() {
    #expect(throws: (any Error).self) { try AccountDecoder.decode(Data(#"{"oauthAccount":{"accountUu"#.utf8)) }
    #expect(throws: (any Error).self) { try AccountDecoder.decode(Data()) }
}
