# Claude Usage edge widget

A thin tab docked to the right edge of your Mac's main display. Hover it to see
your Claude plan's **5-hour session limit** and **weekly limit**: how much is
used and when each resets. Tab colour follows the higher of the two:
green under 60%, amber 60–84%, red 85% and up, grey when there is no data.

No APIs, no network. The numbers come from Claude Code itself.

## Install / uninstall

```bash
scripts/install.sh     # build, install to ~/Applications, start now and at login
scripts/uninstall.sh   # remove app, login item, data and the status line it added
```

Needs the Xcode Command Line Tools (Swift 6) and `jq` (ships with macOS).

## How it works

```
Claude Code ──status JSON──▶ ~/.claude/usage-widget/statusline.sh
                                   │ merges rate_limits (5h + 7d)
                                   ▼
                     ~/.claude/usage-widget/limits.json ◀── watched by ClaudeUsageWidget.app
```

- `install.sh` sets the script as Claude Code's `statusLine` in
  `~/.claude/settings.json` (backup: `settings.json.bak-usage-widget`). If you
  already had a status line it is left alone and the installer tells you.
- The status bar in Claude Code also shows `5h 19% · 7d 6%`.
- The app is an accessory app (no Dock icon) started by the LaunchAgent
  `~/Library/LaunchAgents/local.claudeusagewidget.plist`; launchd restarts it if
  it crashes.

## Limits of this approach

- Numbers refresh only while Claude Code is running and talking to Claude. Usage
  from claude.ai in the browser counts toward the same limits but shows up only
  at Claude Code's next update. The card says how old the numbers are, in orange
  once they are over an hour old.
- After a window's reset time passes without new data, that row shows
  "reset — waiting for new data".

## Development

```bash
scripts/run_tests.sh   # Swift unit tests + status-line script tests
CLAUDE_USAGE_WIDGET_DIR=/tmp/fixture swift run ClaudeUsageWidget   # run against a test folder
```

`Sources/UsageCore` holds the tested logic (parsing, thresholds, text);
`Sources/ClaudeUsageWidget` is the window and views.
