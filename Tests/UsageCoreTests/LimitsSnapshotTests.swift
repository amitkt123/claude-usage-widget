import Foundation
import Testing
@testable import UsageCore

private let twoAccounts = #"""
{"accounts":{
  "acct-a":{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800},"seven_day":{"used_percentage":18,"resets_at":1733900000}}},
  "acct-b":{"updated_at":1733400500,"rate_limits":{"five_hour":{"used_percentage":7,"resets_at":1733411400},"seven_day":{"used_percentage":63,"resets_at":1733950000}}}
}}
"""#

@Test func decodesEachAccountSeparately() throws {
    let file = try SnapshotDecoder.decode(Data(twoAccounts.utf8))
    let a = try #require(file.snapshot(for: "acct-a"))
    #expect(a.session == LimitWindow(usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1733407800)))
    #expect(a.weekly == LimitWindow(usedPercent: 18, resetsAt: Date(timeIntervalSince1970: 1733900000)))
    #expect(a.updatedAt == Date(timeIntervalSince1970: 1733400000))
    let b = try #require(file.snapshot(for: "acct-b"))
    #expect(b.session == LimitWindow(usedPercent: 7, resetsAt: Date(timeIntervalSince1970: 1733411400)))
    #expect(b.weekly == LimitWindow(usedPercent: 63, resetsAt: Date(timeIntervalSince1970: 1733950000)))
    #expect(b.updatedAt == Date(timeIntervalSince1970: 1733400500))
}

@Test func otherAccountHasNoSnapshot() throws {
    let file = try SnapshotDecoder.decode(Data(twoAccounts.utf8))
    #expect(file.snapshot(for: "acct-c") == nil)
}

@Test func loggedOutHasNoSnapshot() throws {
    let file = try SnapshotDecoder.decode(Data(twoAccounts.utf8))
    #expect(file.snapshot(for: nil) == nil)
}

/// The format before accounts held one unattributed set of numbers, which can't be trusted.
@Test func oldSingleAccountFormatHasNoAccounts() throws {
    let old = #"{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800}}}"#
    let file = try SnapshotDecoder.decode(Data(old.utf8))
    #expect(file.accounts.isEmpty)
}

@Test func missingWeeklyIsNil() throws {
    let json = #"{"accounts":{"a":{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800}}}}}"#
    let s = try #require(try SnapshotDecoder.decode(Data(json.utf8)).snapshot(for: "a"))
    #expect(s.weekly == nil)
    #expect(s.session == LimitWindow(usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1733407800)))
}

@Test func missingRateLimitsGivesNoWindows() throws {
    let json = #"{"accounts":{"a":{"updated_at":1733400000}}}"#
    let s = try #require(try SnapshotDecoder.decode(Data(json.utf8)).snapshot(for: "a"))
    #expect(s.session == nil)
    #expect(s.weekly == nil)
}

@Test func incompleteBlockIsNil() throws {
    let json = #"{"accounts":{"a":{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5}}}}}"#
    let s = try #require(try SnapshotDecoder.decode(Data(json.utf8)).snapshot(for: "a"))
    #expect(s.session == nil)
}

@Test func accountWithoutUpdatedAtIsSkipped() throws {
    let json = #"{"accounts":{"a":{"rate_limits":{}},"b":{"updated_at":1733400000}}}"#
    let file = try SnapshotDecoder.decode(Data(json.utf8))
    #expect(file.snapshot(for: "a") == nil)
    #expect(file.snapshot(for: "b") != nil)
}

@Test func throwsOnGarbage() {
    #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data("not json".utf8)) }
}

@Test func throwsOnEmpty() {
    #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data()) }
}

@Test func expiryBoundary() {
    let now = Date(timeIntervalSince1970: 1000)
    #expect(LimitWindow(usedPercent: 1, resetsAt: now).isExpired(now: now))
    #expect(!LimitWindow(usedPercent: 1, resetsAt: now.addingTimeInterval(1)).isExpired(now: now))
}
