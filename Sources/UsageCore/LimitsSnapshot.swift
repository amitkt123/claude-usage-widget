import Foundation

/// One rate-limit window as reported by Claude Code (e.g. the 5-hour or 7-day limit).
public struct LimitWindow: Equatable, Sendable {
    public let usedPercent: Double
    public let resetsAt: Date

    public init(usedPercent: Double, resetsAt: Date) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
    }

    /// A window is expired once its reset time has been reached.
    public func isExpired(now: Date) -> Bool {
        resetsAt <= now
    }
}

/// One account's latest limits.
public struct LimitsSnapshot: Equatable, Sendable {
    public let session: LimitWindow?
    public let weekly: LimitWindow?
    public let updatedAt: Date

    public init(session: LimitWindow?, weekly: LimitWindow?, updatedAt: Date) {
        self.session = session
        self.weekly = weekly
        self.updatedAt = updatedAt
    }
}

/// The contents of `limits.json`, written by the status-line feed script:
/// each account's limits, keyed by its claude.ai account id.
public struct LimitsFile: Equatable, Sendable {
    public let accounts: [String: LimitsSnapshot]

    public init(accounts: [String: LimitsSnapshot]) {
        self.accounts = accounts
    }

    /// The limits for the given account; nil when it has none yet or nobody is logged in.
    public func snapshot(for accountID: String?) -> LimitsSnapshot? {
        guard let accountID else { return nil }
        return accounts[accountID]
    }
}

public enum SnapshotDecoder {
    /// A file in the old single-account format decodes with no accounts, since
    /// its numbers can't be tied to an account. Throws when the data isn't JSON.
    public static func decode(_ data: Data) throws -> LimitsFile {
        let file = try JSONDecoder().decode(FileDTO.self, from: data)
        let accounts = (file.accounts ?? [:]).compactMapValues { entry -> LimitsSnapshot? in
            guard let updated_at = entry.updated_at else { return nil }
            return LimitsSnapshot(
                session: entry.rate_limits?.five_hour?.window,
                weekly: entry.rate_limits?.seven_day?.window,
                updatedAt: Date(timeIntervalSince1970: updated_at)
            )
        }
        return LimitsFile(accounts: accounts)
    }
}

private struct FileDTO: Decodable {
    let accounts: [String: AccountDTO]?
}

private struct AccountDTO: Decodable {
    let updated_at: Double?
    let rate_limits: RateLimitsDTO?
}

private struct RateLimitsDTO: Decodable {
    let five_hour: WindowDTO?
    let seven_day: WindowDTO?
}

private struct WindowDTO: Decodable {
    let used_percentage: Double?
    let resets_at: Double?

    var window: LimitWindow? {
        guard let used_percentage, let resets_at else { return nil }
        return LimitWindow(usedPercent: used_percentage, resetsAt: Date(timeIntervalSince1970: resets_at))
    }
}
