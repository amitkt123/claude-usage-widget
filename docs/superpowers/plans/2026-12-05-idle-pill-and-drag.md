# Idle Pill + Draggable Widget Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the idle strip with a stacked-percent pill and make the widget draggable, snapping to the nearest left/right edge with a remembered position.

**Architecture:** Pure layout maths (`EdgeLayout`) and idle text/colour helpers go in `UsageCore` with tests. The AppKit layer gains drag handling in the content view, an edge-aware root view, UserDefaults persistence and a 1 s collapse guard.

**Tech Stack:** as v1 (Swift 6, SwiftUI/AppKit, Swift Testing).

**Spec:** `docs/superpowers/specs/2026-12-05-idle-pill-and-drag-design.md` (builds on `2026-12-05-claude-usage-widget-design.md`)

## Global Constraints

- Idle pill 76 × 104 pt; expanded card 260 × 176 pt (unchanged).
- Stale threshold 1 h (`UsagePresentation.isStale`); stale idle numbers use `Severity.unknown` (grey).
- Drag starts after the pointer moves more than 3 pt from mouse-down; a plain click does nothing.
- Defaults key `dockPosition` (JSON of `DockPosition`); default `.right`, 0.5, primary display.
- Suite command: `scripts/run_tests.sh`. Commits: plain messages, no AI attribution.

## Review Focus

1. Drop partly off-screen or above the top / below the bottom → snapped frame fully inside `visibleFrame`. (Task 1 tests.)
2. Second display with negative or offset origin → snap and frame maths use that display's `visibleFrame`, not the primary's. (Task 1 tests.)
3. Remembered display unplugged before launch / while running → widget appears on the primary display. (Task 3 manual check.)
4. Hover in → card expands; drag starts from the expanded card → collapses to the pill under the pointer, no flash. (Task 3 manual check.)
5. Expanded card near the top/bottom of the screen → card clamped fully on-screen. (Task 1 tests.)

---

### Task 1: Edge layout maths

**Files:** Create `Sources/UsageCore/EdgeLayout.swift`; Test `Tests/UsageCoreTests/EdgeLayoutTests.swift`

**Interfaces — Produces:**
- `public enum DockEdge: String, Codable, Sendable { case left, right }`
- `public struct DockPosition: Equatable, Codable, Sendable { public var edge: DockEdge; public var centerYFraction: Double; public var displayID: UInt32?; public init(edge:centerYFraction:displayID:); public static let default = DockPosition(edge: .right, centerYFraction: 0.5, displayID: nil) }`
- `public enum EdgeLayout`:
  - `static func snap(frame: CGRect, in visible: CGRect) -> (edge: DockEdge, centerYFraction: Double)` — `.right` if `frame.midX >= visible.midX`, else `.left`; fraction `(frame.midY - visible.minY) / visible.height` clamped to `0...1`.
  - `static func frame(size: CGSize, edge: DockEdge, centerYFraction: Double, in visible: CGRect) -> CGRect` — x = `visible.minX` (left) or `visible.maxX - size.width` (right); y = `visible.minY + fraction * visible.height - size.height / 2`, clamped to `visible.minY ... visible.maxY - size.height`, rounded.

- [ ] **Step 1: Failing tests** (`let vis = CGRect(x: 0, y: 0, width: 1470, height: 923)`, `let pill = CGSize(width: 76, height: 104)`):
  - `snapsRightOfCentre`: frame midX 900, midY 461.5 → `.right`, fraction 0.5.
  - `snapsLeftOfCentre`: frame midX 300 → `.left`.
  - `fractionClampsWhenDroppedOffScreen`: midY 2000 → 1; midY −50 → 0.
  - `rightFrameIsFlush`: `.right`, 0.5 → `CGRect(x: 1394, y: 410, width: 76, height: 104)`.
  - `leftFrameIsFlush`: `.left`, 0.5 → x 0, y 410.
  - `frameClampsAtTopAndBottom`: fraction 1 → y 819; fraction 0 → y 0; card 260×176 at fraction 0.98 → y 747.
  - `worksOnOffsetDisplay`: `visible = CGRect(x: -1920, y: 200, width: 1920, height: 1050)`; snap frame midX −100 → `.right`; frame `.right` 0.5 for pill → x −76, y 673.
  - `dockPositionRoundTripsThroughJSON`: encode/decode `DockPosition(edge: .left, centerYFraction: 0.25, displayID: 3)` equal.
- [ ] **Step 2:** `scripts/run_tests.sh` — Expected: FAIL (`EdgeLayout` not defined).
- [ ] **Step 3:** Implement per Interfaces.
- [ ] **Step 4:** `scripts/run_tests.sh` — Expected: all pass.
- [ ] **Step 5:** `git add -A && git commit -m "Add edge snapping and docking maths"`

### Task 2: Idle pill text and colour

**Files:** Modify `Sources/UsageCore/UsagePresentation.swift`; Test `Tests/UsageCoreTests/UsagePresentationTests.swift`

**Interfaces — Produces:**
- `static func idlePercentText(_ w: LimitWindow?, now: Date) -> String` — `"—"` if nil or expired, else `percentText`.
- `static func idleSeverity(_ w: LimitWindow?, updatedAt: Date, now: Date) -> Severity` — `.unknown` if nil, expired or `isStale(updatedAt, now:)`; else `severity(forPercent:)`.
- Remove `tabSeverity` and its three tests (no caller once the strip is gone).

- [ ] **Step 1: Failing tests:** `idleTextShowsDashForMissingOrExpired` (nil → "—"; `win(40, in: 0)` → "—"; `win(42.6, in: 60)` → "43%"); `idleSeverityGreysStaleData` (`win(90, in: 60)`, updatedAt now−3600 → `.unknown`; updatedAt now−60 → `.critical`); `idleSeverityUnknownForMissingOrExpired`.
- [ ] **Step 2:** run — Expected: FAIL (not defined).
- [ ] **Step 3:** Implement; delete `tabSeverity` + tests.
- [ ] **Step 4:** run — Expected: all pass.
- [ ] **Step 5:** commit "Add idle pill presentation helpers".

### Task 3: Pill view, dragging, persistence

**Files:** Modify `Sources/ClaudeUsageWidget/{WidgetViews,EdgePanelController}.swift`

**Interfaces — Consumes:** Task 1 `DockPosition`, `DockEdge`, `EdgeLayout`; Task 2 `idlePercentText`, `idleSeverity`.
- `WidgetState` gains `@Published var edge: DockEdge = .right`.
- `IdlePill(snapshot:now:edge:)` replaces `CollapsedTab`: two blocks (number `.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()`, label `.system(size: 10, weight: .medium)` secondary): "session", "weekly". Background `.regularMaterial` in `UnevenRoundedRectangle` rounded on the side away from `edge` (radius 12), thin `.white.opacity(0.25)` border. Root: pill gets a fixed `collapsedSize` frame; root alignment `.trailing` for `.right`, `.leading` for `.left`; card corners mirror the same way.
- `EdgePanelController`: `collapsedSize = 76×104`. Holds `position: DockPosition` loaded from `UserDefaults.standard` key `dockPosition` (fallback `.default`). `screen(for:)` = display whose `NSScreenNumber` equals `displayID`, else `NSScreen.screens.first`. `dock(animated:)` uses `EdgeLayout.frame(size:edge:centerYFraction:in:)`; non-animated path goes through `NSAnimationContext` duration 0 + `animator().setFrame` (replaces in-flight animation).
- Drag (in the content view, renamed `InteractionView`): `hitTest` returns self for points inside (SwiftUI gets no mouse events; no controls exist); `acceptsFirstMouse` true. `mouseDown` records `NSEvent.mouseLocation` + window origin; `mouseDragged` past 3 pt → `controller.beginDrag()` (cancel pending collapse, stop collapse guard, `expanded = false`, resize to pill centred under pointer) then moves the panel origin by the delta; `mouseUp` while dragging → `controller.endDrag()`: display = the one whose `frame` contains the pill centre (else primary), `EdgeLayout.snap`, set `state.edge`, save `position`, `dock(animated: true)`. Hover callbacks ignored while dragging.
- Collapse guard: while expanded, a 1 s repeating `Timer`; if `!panel.frame.contains(NSEvent.mouseLocation)` → collapse. Invalidated on collapse.

- [ ] **Step 1:** Implement per above. `swift build` — Expected: `Build complete!`, no warnings.
- [ ] **Step 2:** `scripts/run_tests.sh` — Expected: all pass.
- [ ] **Step 3:** Offscreen render of `IdlePill` (right and left edge; normal, amber/red, stale, no data) with the scratch renderer — Expected: stacked big numbers + labels, correct colours, grey when stale, "—" when missing.
- [ ] **Step 4:** Commit "Show stacked usage pill and make widget draggable".

### Task 4: Reinstall and hands-on check

- [ ] **Step 1:** `scripts/install.sh` — Expected: exit 0, "already configured", agent `state = running`.
- [ ] **Step 2:** User checks: pill visible on the right with session/weekly numbers; hover opens card; drag to the left half → snaps left, card opens rightward; drag up near the top → stays fully on-screen; quit (`launchctl kickstart -k gui/$(id -u)/local.claudeusagewidget`) → reappears where left. With a second display: drag onto it → snaps to its edge.
