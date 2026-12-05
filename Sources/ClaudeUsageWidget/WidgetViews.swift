import SwiftUI
import UsageCore

@MainActor
final class WidgetState: ObservableObject {
    @Published var expanded = false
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

struct WidgetRootView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var state: WidgetState

    var body: some View {
        ZStack(alignment: .trailing) {
            if state.expanded {
                ExpandedCard(snapshot: store.snapshot, now: store.now)
                    .frame(width: EdgePanelController.expandedSize.width,
                           height: EdgePanelController.expandedSize.height)
                    .transition(.opacity)
            } else {
                CollapsedTab(severity: UsagePresentation.tabSeverity(store.snapshot, now: store.now))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .animation(.easeOut(duration: 0.15), value: state.expanded)
    }
}

struct CollapsedTab: View {
    let severity: Severity

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6)
        shape
            .fill(severity.color.gradient)
            .overlay(shape.strokeBorder(.white.opacity(0.35), lineWidth: 1))
    }
}

struct ExpandedCard: View {
    let snapshot: LimitsSnapshot?
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Claude usage")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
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
                Text("Run Claude Code once to load limits")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12))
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
