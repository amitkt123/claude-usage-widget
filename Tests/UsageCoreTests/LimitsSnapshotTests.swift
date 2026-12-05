import Foundation
import Testing
@testable import UsageCore

private let full = #"{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800},"seven_day":{"used_percentage":18,"resets_at":1733900000}}}"#

@Test func decodesBothWindows() throws {
    let s = try SnapshotDecoder.decode(Data(full.utf8))
    #expect(s.session == LimitWindow(usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1733407800)))
    #expect(s.weekly == LimitWindow(usedPercent: 18, resetsAt: Date(timeIntervalSince1970: 1733900000)))
    #expect(s.updatedAt == Date(timeIntervalSince1970: 1733400000))
}

@Test func missingWeeklyIsNil() throws {
    let json = #"{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800}}}"#
    let s = try SnapshotDecoder.decode(Data(json.utf8))
    #expect(s.weekly == nil)
    #expect(s.session == LimitWindow(usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1733407800)))
}

@Test func missingRateLimitsGivesNoWindows() throws {
    let s = try SnapshotDecoder.decode(Data(#"{"updated_at":1733400000}"#.utf8))
    #expect(s.session == nil)
    #expect(s.weekly == nil)
}

@Test func incompleteBlockIsNil() throws {
    let json = #"{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5}}}"#
    let s = try SnapshotDecoder.decode(Data(json.utf8))
    #expect(s.session == nil)
}

@Test func throwsOnGarbage() {
    #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data("not json".utf8)) }
}

@Test func throwsOnEmpty() {
    #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data()) }
}

@Test func throwsWithoutUpdatedAt() {
    #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data(#"{"rate_limits":{}}"#.utf8)) }
}

@Test func expiryBoundary() {
    let now = Date(timeIntervalSince1970: 1000)
    #expect(LimitWindow(usedPercent: 1, resetsAt: now).isExpired(now: now))
    #expect(!LimitWindow(usedPercent: 1, resetsAt: now.addingTimeInterval(1)).isExpired(now: now))
}
