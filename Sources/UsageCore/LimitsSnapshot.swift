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

/// The contents of `limits.json`, written by the status-line feed script.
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

public enum SnapshotDecoder {
    public static func decode(_ data: Data) throws -> LimitsSnapshot {
        let file = try JSONDecoder().decode(FileDTO.self, from: data)
        return LimitsSnapshot(
            session: file.rate_limits?.five_hour?.window,
            weekly: file.rate_limits?.seven_day?.window,
            updatedAt: Date(timeIntervalSince1970: file.updated_at)
        )
    }
}

private struct FileDTO: Decodable {
    let updated_at: Double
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
