import SwiftUI
import UsageCore

@MainActor
final class WidgetState: ObservableObject {
    @Published var expanded = false
    @Published var edge: DockEdge = .right
}

extension Severity {
    var color: Color {
        switch self {
        case .unknown: Color(nsColor: .systemGray)
        case .normal: Color(nsColor: .systemGreen)
        case .warning: Color(nsColor: .systemOrange)
        case .critical: Color(nsColor: .systemRed)
        }
    }
}

extension DockEdge {
    var alignment: Alignment { self == .right ? .trailing : .leading }

    /// Square against the screen edge, rounded on the side facing the screen.
    func shape(radius: CGFloat) -> UnevenRoundedRectangle {
        switch self {
        case .right: UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius)
        case .left: UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius)
        }
    }
}

struct WidgetRootView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var state: WidgetState

    var body: some View {
        ZStack(alignment: state.edge.alignment) {
            if state.expanded {
                ExpandedCard(account: store.account, snapshot: store.snapshot, now: store.now, edge: state.edge)
                    .frame(width: EdgePanelController.expandedSize.width,
                           height: EdgePanelController.expandedSize.height)
                    .transition(.opacity)
            } else {
                // Fixed size so the pill never stretches over the card while the window resizes.
                IdlePill(snapshot: store.snapshot, now: store.now, edge: state.edge)
                    .frame(width: EdgePanelController.collapsedSize.width,
                           height: EdgePanelController.collapsedSize.height)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: state.edge.alignment)
        .environment(\.colorScheme, .dark) // light text on the black background
        .animation(.easeOut(duration: 0.15), value: state.expanded)
    }
}

/// Idle view: session and weekly usage stacked, each labelled underneath;
/// the session also shows how long until it resets.
struct IdlePill: View {
    let snapshot: LimitsSnapshot?
    let now: Date
    let edge: DockEdge

    var body: some View {
        let shape = edge.shape(radius: 12)
        VStack(spacing: 8) {
            figure(snapshot?.session, label: "session",
                   countdown: UsagePresentation.compactCountdown(snapshot?.session, now: now))
            figure(snapshot?.weekly, label: "weekly", countdown: "")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black, in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }

    private func figure(_ window: LimitWindow?, label: String, countdown: String) -> some View {
        let severity = UsagePresentation.idleSeverity(window, updatedAt: snapshot?.updatedAt ?? .distantPast, now: now)
        return VStack(spacing: 0) {
            figureText(UsagePresentation.idleNumberText(window, now: now))
                .foregroundStyle(severity.color)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            if !countdown.isEmpty {
                HStack(spacing: 2) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 7, weight: .bold))
                    Text(countdown)
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                }
                .foregroundStyle(.secondary) // same as the "session"/"weekly" labels
                .padding(.top, 1)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 4)
    }

    /// The big figure, with a smaller "%" so the digits stay large in the narrow pill.
    private func figureText(_ text: String) -> Text {
        var figure = AttributedString(text)
        figure.font = .system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()
        if let sign = figure.range(of: "%") {
            figure[sign].font = .system(size: 15, weight: .semibold, design: .rounded)
        }
        return Text(figure)
    }
}

struct ExpandedCard: View {
    let account: ClaudeAccount?
    let snapshot: LimitsSnapshot?
    let now: Date
    let edge: DockEdge

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Claude usage")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .fixedSize()
                Spacer(minLength: 0)
                // Which account these numbers are for.
                if let email = account?.email {
                    Text(email)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            if let snapshot {
                LimitRow(title: "Session (5h)", window: snapshot.session, now: now) {
                    UsagePresentation.sessionResetText($0, now: now)
                }
                LimitRow(title: "Weekly", window: snapshot.weekly, now: now) {
                    UsagePresentation.weeklyResetText($0, now: now)
                }
                Spacer(minLength: 0)
                Text(UsagePresentation.updatedText(snapshot.updatedAt, now: now))
                    .font(.system(size: 10))
                    .foregroundStyle(UsagePresentation.isStale(snapshot.updatedAt, now: now)
                        ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.tertiary))
            } else {
                Spacer(minLength: 0)
                Text(account == nil
                    ? "Log in to Claude Code to see limits"
                    : "Send a message in Claude Code to load this account's limits")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black, in: edge.shape(radius: 12))
    }
}

struct LimitRow: View {
    let title: String
    let window: LimitWindow?
    let now: Date
    let resetText: (LimitWindow) -> String

    /// An expired window has already reset, so its old percentage is not shown.
    private var active: LimitWindow? {
        guard let window, !window.isExpired(now: now) else { return nil }
        return window
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
                Text(active.map { UsagePresentation.percentText($0.usedPercent) } ?? "—")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            UsageBar(
                fraction: active.map { UsagePresentation.fraction($0.usedPercent) } ?? 0,
                color: active.map { UsagePresentation.severity(forPercent: $0.usedPercent).color } ?? Severity.unknown.color
            )
            Text(window.map(resetText) ?? "no data yet")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}

struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 6)
    }
}
