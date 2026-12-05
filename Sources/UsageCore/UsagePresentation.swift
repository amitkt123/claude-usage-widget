import Foundation

public enum Severity: Int, Comparable, Sendable {
    case unknown, normal, warning, critical

    public static func < (lhs: Severity, rhs: Severity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Pure formatting and threshold logic for the widget. Every function takes `now`
/// explicitly so it stays deterministic and testable.
public enum UsagePresentation {
    static let resetPendingText = "reset — waiting for new data"

    public static func percentText(_ p: Double) -> String {
        "\(Int(p.rounded()))%"
    }

    public static func fraction(_ p: Double) -> Double {
        min(max(p / 100, 0), 1)
    }

    /// Thresholds apply to the rounded value, so the colour always matches the number shown.
    public static func severity(forPercent p: Double) -> Severity {
        let shown = p.rounded()
        if shown >= 85 { return .critical }
        if shown >= 60 { return .warning }
        return .normal
    }

    /// Idle pill number, without a % sign: "—" when the window is missing or has already reset.
    public static func idleNumberText(_ w: LimitWindow?, now: Date) -> String {
        guard let w, !w.isExpired(now: now) else { return "—" }
        return "\(Int(w.usedPercent.rounded()))"
    }

    /// Time until reset, e.g. "2h 13m", "13m", "<1m"; "reset" once passed, "" when there is no window.
    public static func compactCountdown(_ w: LimitWindow?, now: Date) -> String {
        guard let w else { return "" }
        if w.isExpired(now: now) { return "reset" }
        let seconds = w.resetsAt.timeIntervalSince(now)
        if seconds < 60 { return "<1m" }
        let totalMinutes = Int(seconds / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    /// Idle pill colour: grey when missing, reset, or the data is over an hour old.
    public static func idleSeverity(_ w: LimitWindow?, updatedAt: Date, now: Date) -> Severity {
        guard let w, !w.isExpired(now: now), !isStale(updatedAt, now: now) else { return .unknown }
        return severity(forPercent: w.usedPercent)
    }

    public static func sessionResetText(_ w: LimitWindow, now: Date) -> String {
        if w.isExpired(now: now) { return resetPendingText }
        return "resets in " + compactCountdown(w, now: now)
    }

    public static func weeklyResetText(_ w: LimitWindow, now: Date, timeZone: TimeZone = .current) -> String {
        if w.isExpired(now: now) { return resetPendingText }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEE h:mm a"
        return "resets " + formatter.string(from: w.resetsAt)
    }

    public static func updatedText(_ updatedAt: Date, now: Date) -> String {
        let age = now.timeIntervalSince(updatedAt)
        if age < 60 { return "updated just now" }
        if age < 3600 { return "updated \(Int(age / 60)) min ago" }
        if age < 86400 { return "updated \(Int(age / 3600)) h ago" }
        return "updated \(Int(age / 86400)) d ago"
    }

    public static func isStale(_ updatedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(updatedAt) >= 3600
    }
}
