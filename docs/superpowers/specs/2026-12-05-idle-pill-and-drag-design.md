# Idle Pill + Draggable Widget — Design (change to v1)

Date: 2026-12-05 · Status: approved · Builds on `2026-12-05-claude-usage-widget-design.md`

## Why

After using v1 the user found the 12 pt colour strip effectively hidden. They want the
numbers visible without hovering, and want to move the widget.

## What changes

**Idle pill** replaces the strip (~76 × 104 pt), stacked vertically:

```
┌─────────┐
│   19%   │   big number, coloured by that window's level
│ session │   small label
│    6%   │
│  weekly │
└─────────┘
```

- Window absent or past its `resets_at` → "—".
- Data older than 1 h → both numbers grey (an old reading must not look live).
- Flush with its edge; rounded on the side facing the screen; material background.

**Hover** still opens the existing full card, docked to the same edge (so it opens
toward the screen centre), vertically centred on the pill and kept on-screen.

**Dragging:** press and drag the widget anywhere, including onto another display.
On release it snaps to the nearest left or right edge of the display it was dropped
on, at the drop height (kept fully inside `visibleFrame`). No expanding while
dragging. Position (edge, relative height, display) is remembered across restarts;
if that display is gone, the primary display is used. Default: right edge, centred,
primary display.

**Review fixes folded in:** idle pill has a fixed size during transitions (no colour
flash on collapse); while expanded, a 1 s check collapses the card if the pointer is
outside it (missed mouse-exit after sleep/lock/Mission Control); a re-dock replaces
any in-flight animation.

## Approaches

Drag handling: (1) **custom mouse handling in the panel's content view (chosen)**:
needed to suppress hover during a drag and to snap on release; (2)
`isMovableByWindowBackground` + snap on `windowDidMove`: fires during the drag too,
and fights the hover expand/collapse. Rejected.

## Constraints

Unchanged from v1 (no network, no third-party code). Snapping and frame maths live in
the tested `UsageCore`; the ruling "dock to primary display" from v1 is replaced by
"dock to the display it was dropped on".
