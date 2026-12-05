import Foundation
import Testing
@testable import UsageCore

private let now = Date(timeIntervalSince1970: 1_733_400_000)
private func win(_ p: Double, in secs: TimeInterval) -> LimitWindow {
    LimitWindow(usedPercent: p, resetsAt: now.addingTimeInterval(secs))
}

@Test func percentRoundsAndAllowsOver100() {
    #expect(UsagePresentation.percentText(42.6) == "43%")
    #expect(UsagePresentation.percentText(101.4) == "101%")
}

@Test func fractionClamps() {
    #expect(UsagePresentation.fraction(101.4) == 1)
    #expect(UsagePresentation.fraction(-3) == 0)
    #expect(UsagePresentation.fraction(42) == 0.42)
}

@Test func severityThresholdsUseRoundedValue() {
    #expect(UsagePresentation.severity(forPercent: 59.4) == .normal)
    #expect(UsagePresentation.severity(forPercent: 60) == .warning)
    #expect(UsagePresentation.severity(forPercent: 84.6) == .critical)
    #expect(UsagePresentation.severity(forPercent: 101.4) == .critical)
}

@Test func sessionResetText() {
    #expect(UsagePresentation.sessionResetText(win(1, in: 2 * 3600 + 13 * 60 + 30), now: now) == "resets in 2h 13m")
    #expect(UsagePresentation.sessionResetText(win(1, in: 13 * 60), now: now) == "resets in 13m")
    #expect(UsagePresentation.sessionResetText(win(1, in: 20), now: now) == "resets in <1m")
    #expect(UsagePresentation.sessionResetText(win(1, in: 0), now: now) == "reset — waiting for new data")
}

@Test func weeklyResetText() {
    // 1733432400 = Thu 2024-12-05 21:00 UTC
    let w = LimitWindow(usedPercent: 1, resetsAt: Date(timeIntervalSince1970: 1_733_432_400))
    #expect(UsagePresentation.weeklyResetText(w, now: now, timeZone: TimeZone(identifier: "UTC")!) == "resets Thu 9:00 PM")
    #expect(UsagePresentation.weeklyResetText(win(1, in: -1), now: now) == "reset — waiting for new data")
}

@Test func updatedText() {
    #expect(UsagePresentation.updatedText(now.addingTimeInterval(-30), now: now) == "updated just now")
    #expect(UsagePresentation.updatedText(now.addingTimeInterval(-3 * 60), now: now) == "updated 3 min ago")
    #expect(UsagePresentation.updatedText(now.addingTimeInterval(-2 * 3600), now: now) == "updated 2 h ago")
    #expect(UsagePresentation.updatedText(now.addingTimeInterval(-3 * 86400), now: now) == "updated 3 d ago")
}

@Test func staleAfterOneHour() {
    #expect(!UsagePresentation.isStale(now.addingTimeInterval(-3599), now: now))
    #expect(UsagePresentation.isStale(now.addingTimeInterval(-3600), now: now))
}

@Test func idleNumberShowsPercentSign() {
    #expect(UsagePresentation.idleNumberText(nil, now: now) == "—")
    #expect(UsagePresentation.idleNumberText(win(40, in: 0), now: now) == "—")
    #expect(UsagePresentation.idleNumberText(win(42.6, in: 60), now: now) == "43%")
    #expect(UsagePresentation.idleNumberText(win(101.4, in: 60), now: now) == "101%")
}

@Test func compactCountdown() {
    #expect(UsagePresentation.compactCountdown(nil, now: now) == "")
    #expect(UsagePresentation.compactCountdown(win(1, in: 0), now: now) == "reset")
    #expect(UsagePresentation.compactCountdown(win(1, in: 2 * 3600 + 13 * 60 + 30), now: now) == "2h 13m")
    #expect(UsagePresentation.compactCountdown(win(1, in: 13 * 60), now: now) == "13m")
    #expect(UsagePresentation.compactCountdown(win(1, in: 20), now: now) == "<1m")
}

@Test func idleSeverityGreysStaleData() {
    #expect(UsagePresentation.idleSeverity(win(90, in: 60), updatedAt: now.addingTimeInterval(-3600), now: now) == .unknown)
    #expect(UsagePresentation.idleSeverity(win(90, in: 60), updatedAt: now.addingTimeInterval(-60), now: now) == .critical)
}

@Test func idleSeverityUnknownForMissingOrExpired() {
    #expect(UsagePresentation.idleSeverity(nil, updatedAt: now, now: now) == .unknown)
    #expect(UsagePresentation.idleSeverity(win(90, in: -1), updatedAt: now, now: now) == .unknown)
    #expect(UsagePresentation.idleSeverity(win(65, in: 60), updatedAt: now, now: now) == .warning)
}
