# Claude Usage Edge Widget — Design

Date: 2026-12-05 · Status: approved

## Intent

An always-visible tab docked to the screen edge of this MacBook. On hover it
expands to show the Claude plan's **5-hour session limit** and **weekly limit**
(used %, time until reset). Glanceable, so the user is not surprised by a
limit mid-task. No API calls.

## Goals

- Thin tab on the right edge, vertically centred, coloured by the higher of
  the two percentages (green < 60, amber 60–84, red ≥ 85).
- Hover expands to a small card: Session (5h) % + bar + "resets in 2h 13m";
  Weekly % + bar + "resets Thu 9:00 PM"; "updated N min ago".
- Floats above normal windows, on every Space, including full-screen apps.
- No Dock icon, starts at login.

## Non-goals / anti-goals

- No network access of any kind from the widget. No API keys, no scraping.
- No token-based estimates: Anthropic does not publish token caps, so guessed
  numbers would mislead. Only the real percentages Claude Code reports.
- Not a WidgetKit / Notification Centre widget (cannot dock or expand on hover).

## Constraints

- Data source: Claude Code (v2.1.337) passes `rate_limits.five_hour` and
  `rate_limits.seven_day` (`used_percentage`, `resets_at` epoch seconds) to the
  status-line command on stdin. Each block is optional (absent when not
  reported or after its reset time has passed).
- Numbers refresh only while Claude Code is running; the widget must show
  staleness instead of pretending to be live.
- Tooling on hand: Swift 6.4 (Command Line Tools), `/usr/bin/jq`. No Xcode
  project, no third-party dependencies.

## Approaches

1. **Native SwiftUI app + status-line feed (chosen).** A status-line script
   writes the `rate_limits` JSON to a local file; a tiny SwiftUI app watches
   that file. Real numbers, no installs, full control over docking and hover.
2. Übersicht / Hammerspoon widget. Needs a third-party app; hover-to-expand
   docking is awkward. Rejected.
3. Estimate from transcript token counts in `~/.claude/projects`. No published
   limits to divide by, so percentages would be guesses. Rejected.

## Design

**Feed.** `~/.claude/usage-widget/statusline.sh`, set as Claude Code's
`statusLine` command (none is configured today). Reads stdin JSON; if
`rate_limits` is present, writes `{rate_limits, updated_at}` atomically
(tmp file + `mv`) to `~/.claude/usage-widget/limits.json`. If absent, leaves
the last file untouched. Prints a short status line, e.g. `5h 42% · 7d 18%`.

**App.** Swift package, executable target wrapped into
`~/Applications/ClaudeUsageWidget.app` (`LSUIElement`, ad-hoc signed).
- Borderless non-activating `NSPanel`, level floating,
  `canJoinAllSpaces + stationary + fullScreenAuxiliary`, transparent.
- Collapsed: ~12×80 pt pill flush with the right edge of the main screen.
  Hover → animates to ~250×170 card anchored to the same edge; mouse exit →
  collapses after a short delay.
- Reads `limits.json` on launch, on file change (directory watch), and
  re-renders every 30 s for countdowns / staleness.
- States: no file yet → grey tab, card says "Run Claude Code once to load
  limits"; a block whose `resets_at` has passed → "reset — waiting for new
  data"; data older than 1 h → "updated N h ago" in muted text.
- Login start: LaunchAgent `~/Library/LaunchAgents/<id>.plist` (`RunAtLoad`).

**Testable core.** A library target holds parsing, colour thresholds, reset
and staleness formatting; unit-tested. The window code is thin and verified by
running it.

## Calls left to the builder

Exact sizes, colours, fonts, animation timings; bundle identifier; install
script layout.
