# Claude Usage Edge Widget Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A right-edge tab on this Mac that expands on hover to show the Claude 5-hour and weekly limit usage, fed by Claude Code's status-line data, with no network calls.

**Architecture:** A bash status-line script (run by Claude Code) merges `rate_limits` into `~/.claude/usage-widget/limits.json`. A SwiftUI/AppKit accessory app watches that folder and renders a borderless floating `NSPanel` docked to the right edge. Pure logic (decoding, thresholds, text) lives in a tested library target; the window layer is thin and verified by running.

**Tech Stack:** Swift 6 / SwiftPM (Command Line Tools, no Xcode project), SwiftUI + AppKit, Swift Testing (`import Testing`), bash + `/usr/bin/jq`, launchd LaunchAgent.

**Spec:** `docs/superpowers/specs/2026-12-05-claude-usage-widget-design.md`

## Global Constraints

- No network access anywhere: no URLSession, no curl, no API keys.
- No token-based estimates; only the percentages Claude Code reports.
- No third-party dependencies (SwiftPM packages, Homebrew tools).
- Platform floor: `.macOS(.v14)`; swift-tools-version 6.0.
- Data dir: `~/.claude/usage-widget/`, overridable by env `CLAUDE_USAGE_WIDGET_DIR` (tests + local runs).
- Feed file: `limits.json` = `{"updated_at": <epoch s>, "rate_limits": {"five_hour": {"used_percentage": n, "resets_at": <epoch s>}, "seven_day": {...}}}`.
- Colours: green < 60, amber 60–84, red ≥ 85 (applied to the **rounded** percent the user sees); grey when no data.
- Bundle id / LaunchAgent label: `local.claudeusagewidget`. App: `~/Applications/ClaudeUsageWidget.app`.
- Commit messages: plain, no AI attribution or co-author trailers.
- Toolchain quirk: the very first `swift test` in a fresh package may fail with `error: fatalError` from `emit-module`; rerun once before treating it as a real failure.

## Review Focus

1. A block's `resets_at` passes while Claude Code is idle (no new data) → card shows "reset — waiting for new data" and that block no longer colours the tab. (Task 2 tests.)
2. `limits.json` empty, half-written or garbage → widget keeps the last good numbers and never crashes. (Task 1 decoder throws; Task 4 store keeps previous; manual check in Task 4.)
3. `used_percentage` fractional or above 100 (42.6, 101.4) → shows "43%" / "101%", bar caps at full, colour red. (Task 2 tests.)
4. Status-line input with no `rate_limits`, only one block, or empty/invalid stdin → script exits 0, keeps the other block from the previous file, never clobbers it. (Task 3 tests.)
5. Display change (external monitor plugged/unplugged, resolution change, Dock resize) → tab re-docks to the right edge of the main screen's `visibleFrame`. (Manual check in Task 4.)

---

## File Structure

```
Package.swift
.gitignore                                  # .build/
Sources/UsageCore/LimitsSnapshot.swift      # model + JSON decoding
Sources/UsageCore/UsagePresentation.swift   # severity, percent, reset/staleness text
Sources/ClaudeUsageWidget/main.swift        # NSApplication bootstrap (accessory policy)
Sources/ClaudeUsageWidget/UsageStore.swift  # loads limits.json, folder watch, 30 s tick
Sources/ClaudeUsageWidget/EdgePanelController.swift # NSPanel, docking, hover expand/collapse
Sources/ClaudeUsageWidget/WidgetViews.swift # CollapsedTab, ExpandedCard SwiftUI views
Tests/UsageCoreTests/LimitsSnapshotTests.swift
Tests/UsageCoreTests/UsagePresentationTests.swift
scripts/statusline.sh                       # Claude Code status-line feed
scripts/test_statusline.sh                  # bash tests for the feed
scripts/install.sh / scripts/uninstall.sh
packaging/Info.plist                        # LSUIElement bundle plist
README.md
```

---

### Task 1: Package scaffold + snapshot model and decoding

**Files:**
- Create: `Package.swift`, `.gitignore`, `Sources/UsageCore/LimitsSnapshot.swift`, `Sources/ClaudeUsageWidget/main.swift` (placeholder that just runs `NSApplication.shared.run()` so the package builds; replaced in Task 4)
- Test: `Tests/UsageCoreTests/LimitsSnapshotTests.swift`

**Interfaces:**
- Produces:
  - `public struct LimitWindow: Equatable, Sendable { public let usedPercent: Double; public let resetsAt: Date; public init(usedPercent:resetsAt:); public func isExpired(now: Date) -> Bool }` — expired when `resetsAt <= now`.
  - `public struct LimitsSnapshot: Equatable, Sendable { public let session: LimitWindow?; public let weekly: LimitWindow?; public let updatedAt: Date; public init(session:weekly:updatedAt:) }`
  - `public enum SnapshotDecoder { public static func decode(_ data: Data) throws -> LimitsSnapshot }`
- Package: library `UsageCore`, executable `ClaudeUsageWidget` (depends on `UsageCore`), test target `UsageCoreTests`.

- [ ] **Step 1: Write the failing tests** (Swift Testing, `@testable import UsageCore`)

```swift
let full = #"{"updated_at":1733400000,"rate_limits":{"five_hour":{"used_percentage":42.5,"resets_at":1733407800},"seven_day":{"used_percentage":18,"resets_at":1733900000}}}"#
@Test func decodesBothWindows() throws {
  let s = try SnapshotDecoder.decode(Data(full.utf8))
  #expect(s.session == LimitWindow(usedPercent: 42.5, resetsAt: Date(timeIntervalSince1970: 1733407800)))
  #expect(s.weekly == LimitWindow(usedPercent: 18, resetsAt: Date(timeIntervalSince1970: 1733900000)))
  #expect(s.updatedAt == Date(timeIntervalSince1970: 1733400000))
}
@Test func missingWeeklyIsNil()            // seven_day absent → weekly == nil, session decoded
@Test func missingRateLimitsGivesNoWindows() // {"updated_at":1733400000} → session == nil && weekly == nil
@Test func incompleteBlockIsNil()          // five_hour has only used_percentage → session == nil
@Test func throwsOnGarbage()  { #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data("not json".utf8)) } }
@Test func throwsOnEmpty()    { #expect(throws: (any Error).self) { try SnapshotDecoder.decode(Data()) } }
@Test func throwsWithoutUpdatedAt()        // {"rate_limits":{}} → throws
@Test func expiryBoundary() {
  let now = Date(timeIntervalSince1970: 1000)
  #expect(LimitWindow(usedPercent: 1, resetsAt: now).isExpired(now: now))
  #expect(!LimitWindow(usedPercent: 1, resetsAt: now.addingTimeInterval(1)).isExpired(now: now))
}
```

- [ ] **Step 2: Run** `swift test` — Expected: FAIL (types not defined).
- [ ] **Step 3: Implement** `LimitsSnapshot.swift` with private `Decodable` DTOs using snake_case keys; a block becomes `nil` unless both fields are present.
- [ ] **Step 4: Run** `swift test` — Expected: all 8 tests pass.
- [ ] **Step 5: Commit** `git add -A && git commit -m "Add package scaffold and limits snapshot decoding"`

---

### Task 2: Presentation logic

**Files:**
- Create: `Sources/UsageCore/UsagePresentation.swift`
- Test: `Tests/UsageCoreTests/UsagePresentationTests.swift`

**Interfaces:**
- Consumes: `LimitWindow`, `LimitsSnapshot` (Task 1).
- Produces:
  - `public enum Severity: Int, Comparable, Sendable { case unknown, normal, warning, critical }`
  - `public enum UsagePresentation` with static funcs:
    - `percentText(_ p: Double) -> String` — `"\(Int(p.rounded()))%"`
    - `fraction(_ p: Double) -> Double` — `p/100` clamped to `0...1`
    - `severity(forPercent p: Double) -> Severity` — on the rounded value: `< 60` normal, `60..<85` warning, `>= 85` critical
    - `tabSeverity(_ s: LimitsSnapshot?, now: Date) -> Severity` — max over non-expired windows; `.unknown` if nil or none active
    - `sessionResetText(_ w: LimitWindow, now: Date) -> String` — `"resets in 2h 13m"`, `"resets in 13m"` when < 1 h, `"resets in <1m"` when < 60 s; floor minutes
    - `weeklyResetText(_ w: LimitWindow, now: Date, timeZone: TimeZone = .current) -> String` — `"resets " + DateFormatter("EEE h:mm a", locale en_US_POSIX, timeZone)`
    - Both reset funcs return `"reset — waiting for new data"` when `w.isExpired(now:)`
    - `updatedText(_ updatedAt: Date, now: Date) -> String` — `< 60 s` "updated just now"; `< 1 h` "updated N min ago"; `< 24 h` "updated N h ago"; else "updated N d ago" (floor)
    - `isStale(_ updatedAt: Date, now: Date) -> Bool` — age `>= 3600`

- [ ] **Step 1: Write the failing tests**

```swift
let now = Date(timeIntervalSince1970: 1_733_400_000)
func win(_ p: Double, in secs: TimeInterval) -> LimitWindow { .init(usedPercent: p, resetsAt: now.addingTimeInterval(secs)) }

@Test func percentRoundsAndAllowsOver100() { #expect(UsagePresentation.percentText(42.6) == "43%"); #expect(UsagePresentation.percentText(101.4) == "101%") }
@Test func fractionClamps() { #expect(UsagePresentation.fraction(101.4) == 1); #expect(UsagePresentation.fraction(-3) == 0); #expect(UsagePresentation.fraction(42) == 0.42) }
@Test func severityThresholdsUseRoundedValue() {
  #expect(UsagePresentation.severity(forPercent: 59.4) == .normal)
  #expect(UsagePresentation.severity(forPercent: 60) == .warning)
  #expect(UsagePresentation.severity(forPercent: 84.6) == .critical)   // shows "85%"
  #expect(UsagePresentation.severity(forPercent: 101.4) == .critical)
}
@Test func tabSeverityIgnoresExpiredWindows() {
  let s = LimitsSnapshot(session: win(95, in: -10), weekly: win(30, in: 3600), updatedAt: now)
  #expect(UsagePresentation.tabSeverity(s, now: now) == .normal)
}
@Test func tabSeverityTakesMax()     // session 70 (warning), weekly 90 (critical) → .critical
@Test func tabSeverityUnknownWithoutData() // nil → .unknown; both windows expired → .unknown
@Test func sessionResetText() {
  #expect(UsagePresentation.sessionResetText(win(1, in: 2*3600 + 13*60 + 30), now: now) == "resets in 2h 13m")
  #expect(UsagePresentation.sessionResetText(win(1, in: 13*60), now: now) == "resets in 13m")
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
  #expect(UsagePresentation.updatedText(now.addingTimeInterval(-3*60), now: now) == "updated 3 min ago")
  #expect(UsagePresentation.updatedText(now.addingTimeInterval(-2*3600), now: now) == "updated 2 h ago")
  #expect(UsagePresentation.updatedText(now.addingTimeInterval(-3*86400), now: now) == "updated 3 d ago")
}
@Test func staleAfterOneHour() { #expect(!UsagePresentation.isStale(now.addingTimeInterval(-3599), now: now)); #expect(UsagePresentation.isStale(now.addingTimeInterval(-3600), now: now)) }
```

- [ ] **Step 2: Run** `swift test` — Expected: FAIL (`UsagePresentation` not defined).
- [ ] **Step 3: Implement** `UsagePresentation.swift` per the Interfaces block.
- [ ] **Step 4: Run** `swift test` — Expected: all tests pass.
- [ ] **Step 5: Commit** `git add -A && git commit -m "Add usage presentation logic"`

---

### Task 3: Status-line feed script

**Files:**
- Create: `scripts/statusline.sh` (executable, `#!/bin/bash`, `set -u`, never `set -e`)
- Test: `scripts/test_statusline.sh`

**Interfaces:**
- Input: Claude Code status-line JSON on stdin; reads `.rate_limits.five_hour` / `.rate_limits.seven_day` (`used_percentage`, `resets_at`).
- Output file: `${CLAUDE_USAGE_WIDGET_DIR:-$HOME/.claude/usage-widget}/limits.json` in the Global Constraints format.
- Stdout: blocks present in **this** input, rounded with jq `round`, joined by `" · "`: `5h 42% · 7d 18%`; empty line if neither.
- Behaviour: if this input has `five_hour` or `seven_day`, merge into the previous file (`previous.rate_limits * new.rate_limits`, so a missing block keeps its old value), set `updated_at` to `date +%s`, write to a temp file in the same dir, `mv` into place. Otherwise leave the file untouched. Always exit 0. `mkdir -p` the dir.

- [ ] **Step 1: Write the failing test script.** Uses `export CLAUDE_USAGE_WIDGET_DIR=$(mktemp -d)`, a `check` helper that prints PASS/FAIL and exits 1 on any failure. Cases:
  1. Full input (five_hour 42 / resets 2000000000, seven_day 18 / 2000500000) → stdout `5h 42% · 7d 18%`; `jq .rate_limits.five_hour.used_percentage` = `42`; `updated_at` is a number.
  2. Next input with only seven_day 20 → stdout `7d 20%`; file five_hour still `42`, seven_day `20`.
  3. Input `{"model":{"id":"x"}}` → stdout empty, exit 0, file byte-identical (`cmp`).
  4. Empty stdin and `not json` stdin → exit 0, file byte-identical.
  5. five_hour 42.6 → stdout `5h 43%`.
  6. Fresh dir that does not exist yet → script creates it and the file.
- [ ] **Step 2: Run** `bash scripts/test_statusline.sh` — Expected: FAIL (script missing).
- [ ] **Step 3: Implement** `scripts/statusline.sh`; `chmod +x`.
- [ ] **Step 4: Run** `bash scripts/test_statusline.sh` — Expected: every case PASS, exit 0.
- [ ] **Step 5: Commit** `git add scripts && git commit -m "Add status-line feed script with tests"`

---

### Task 4: Edge panel app

**Files:**
- Create: `Sources/ClaudeUsageWidget/UsageStore.swift`, `EdgePanelController.swift`, `WidgetViews.swift`
- Modify: `Sources/ClaudeUsageWidget/main.swift`

**Interfaces:**
- Consumes: `SnapshotDecoder`, `LimitsSnapshot`, `UsagePresentation`, `Severity` (Tasks 1–2).
- Produces (internal to the app):
  - `@MainActor final class UsageStore: ObservableObject { @Published private(set) var snapshot: LimitsSnapshot?; @Published private(set) var now: Date; init(directory: URL) }` — loads on init; watches the **directory** with `DispatchSource.makeFileSystemObjectSource(.write)` (atomic `mv` replaces the file inode); creates the directory if missing; on decode failure or missing file keeps the previous `snapshot`; `Timer` every 30 s updates `now`.
  - `@MainActor final class EdgePanelController { init(store: UsageStore); func show() }`
- Window spec:
  - `NSPanel`, styleMask `[.borderless, .nonactivatingPanel]`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = true`, level `.floating`, `collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]`, `hidesOnDeactivate = false`.
  - Collapsed frame 12 × 84 pt, expanded 260 × 176 pt; both flush with `NSScreen.main!.visibleFrame.maxX`, vertically centred on it.
  - Hover: `NSTrackingArea` (`.mouseEnteredAndExited, .activeAlways, .inVisibleRect`) on the hosting view. Enter → expand immediately; exit → collapse after 0.35 s unless re-entered. Animate with `NSAnimationContext` duration 0.18 s, `panel.animator().setFrame`.
  - Re-dock on `NSApplication.didChangeScreenParametersNotification`.
- Views: `CollapsedTab` = capsule left-rounded, filled with the `tabSeverity` colour (green/amber/red/grey). `ExpandedCard` = `.regularMaterial` rounded card: rows "Session (5h)" and "Weekly", each with `percentText`, a bar of `fraction` tinted by `severity(forPercent:)`, and the reset text; footer `updatedText` (secondary colour, orange when `isStale`). No snapshot → card shows "Run Claude Code once to load limits". A nil window → that row shows "—" and "no data yet".
- `main.swift`: `NSApplication.shared.setActivationPolicy(.accessory)`; directory from env `CLAUDE_USAGE_WIDGET_DIR` else `~/.claude/usage-widget`; create store + controller, `show()`, `run()`.

- [ ] **Step 1: Implement** the three files and `main.swift` per the spec above.
- [ ] **Step 2: Build** `swift build` — Expected: `Build complete!`, no warnings from our sources. `swift test` still green.
- [ ] **Step 3: Run against fixture data.**
  ```bash
  d=$(mktemp -d); now=$(date +%s)
  printf '{"updated_at":%s,"rate_limits":{"five_hour":{"used_percentage":72,"resets_at":%s},"seven_day":{"used_percentage":18,"resets_at":%s}}}' $now $((now+7980)) $((now+400000)) > $d/limits.json
  CLAUDE_USAGE_WIDGET_DIR=$d swift run ClaudeUsageWidget &
  ```
  Expected: amber tab on the right edge; hover shows card with 72% / "resets in 2h 13m" and 18% / weekday time; leaving collapses it. No Dock icon.
- [ ] **Step 4: Live-update + robustness checks** (app still running):
  - Rewrite the file with five_hour 91 via temp file + `mv` → tab turns red within ~1 s.
  - `echo garbage > $d/limits.json` → widget keeps showing the last numbers, no crash.
  - Switch to a full-screen app and another Space → tab still visible.
  - Change display resolution in System Settings (or plug/unplug a monitor) → tab re-docks to the right edge.
  - Quit with `kill %1`.
- [ ] **Step 5: Commit** `git add Sources && git commit -m "Add docked edge panel app"`

---

### Task 5: Packaging, install and login start

**Files:**
- Create: `packaging/Info.plist`, `scripts/install.sh`, `scripts/uninstall.sh`, `README.md`

**Interfaces:**
- Consumes: release binary `.build/release/ClaudeUsageWidget`; `scripts/statusline.sh` (Task 3).
- `Info.plist`: `CFBundleIdentifier` `local.claudeusagewidget`, `CFBundleExecutable` `ClaudeUsageWidget`, `CFBundleName` `Claude Usage Widget`, `LSUIElement` true, `LSMinimumSystemVersion` 14.0.
- `install.sh` (idempotent, `set -euo pipefail`):
  1. `swift build -c release`; assemble `~/Applications/ClaudeUsageWidget.app/Contents/{MacOS,Info.plist}`; `codesign --force --sign -` the bundle.
  2. Copy `statusline.sh` to `~/.claude/usage-widget/statusline.sh`, `chmod +x`.
  3. `~/.claude/settings.json`: back up to `settings.json.bak-usage-widget`; if `.statusLine` is absent, set `{"type":"command","command":"$HOME/.claude/usage-widget/statusline.sh"}` (expanded absolute path) via jq → temp → `mv`, keeping mode 600; if present and different, print a warning with the line to add and leave it alone.
  4. Write `~/Library/LaunchAgents/local.claudeusagewidget.plist` (`ProgramArguments` = bundle executable path, `RunAtLoad` true, `KeepAlive` `{SuccessfulExit: false}`); `launchctl bootout gui/$(id -u)/local.claudeusagewidget 2>/dev/null || true`; `launchctl bootstrap gui/$(id -u) <plist>`.
- `uninstall.sh`: bootout, remove plist and app; remove `.statusLine` from settings only if its command equals ours; remove `~/.claude/usage-widget`.

- [ ] **Step 1: Write** `packaging/Info.plist`, `scripts/install.sh`, `scripts/uninstall.sh`.
- [ ] **Step 2: Run** `bash scripts/install.sh` twice — Expected: both runs succeed; second makes no further settings change.
- [ ] **Step 3: Verify install.**
  - `launchctl print gui/$(id -u)/local.claudeusagewidget | grep -E 'state|pid'` → `state = running`.
  - `jq .statusLine ~/.claude/settings.json` → our command object.
  - `echo '{"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":2000000000}}}' | ~/.claude/usage-widget/statusline.sh` → prints `5h 12%`, widget turns green.
  - Send one message in a Claude Code session → `limits.json` `updated_at` refreshes with real numbers; status line shows `5h N% · 7d N%`.
  - `pkill ClaudeUsageWidget` → launchd restarts it (non-zero exit) — or log out/in shows it at login.
- [ ] **Step 4: Write** `README.md`: what it is, install/uninstall commands, how data flows, the "refreshes only while Claude Code runs" caveat.
- [ ] **Step 5: Commit** `git add packaging scripts README.md && git commit -m "Add install, uninstall and login start"`
