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
                                   │ after each reply: rate_limits (5h + 7d),
                                   │ filed under the logged-in account
                                   ▼
                     ~/.claude/usage-widget/limits.json ◀── watched by ClaudeUsageWidget.app
                                                          ◀── ~/.claude.json says which account to show
```

- **Several accounts.** The widget always shows the account Claude Code is
  logged in with (`oauthAccount` in `~/.claude.json`); its email is on the
  card. Each account's numbers are kept apart, so after `/login` to another
  account the widget switches within 5 seconds and shows that account's last
  numbers, or none until its first reply. The status JSON doesn't say which
  account it is for, so the feed stores numbers only right after a reply (the
  session's API time grew) and files them under the account logged in at that
  moment. An idle session that still shows the old account's numbers can't
  overwrite the new account's.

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
- A session started under `CLAUDE_CONFIG_DIR` files its numbers under that
  directory's account; the widget shows the account in `~/.claude.json`.
- If a session that was open before a `/login` keeps using the old account,
  its next reply is filed under the new one. Restart sessions after switching
  accounts if the numbers look wrong.

## Development

```bash
scripts/run_tests.sh   # Swift unit tests + status-line script tests
CLAUDE_USAGE_WIDGET_DIR=/tmp/fixture CLAUDE_USAGE_WIDGET_ACCOUNT_FILE=/tmp/fixture/claude.json \
    swift run ClaudeUsageWidget   # run against a test folder and account
```

`Sources/UsageCore` holds the tested logic (parsing, thresholds, text);
`Sources/ClaudeUsageWidget` is the window and views.
