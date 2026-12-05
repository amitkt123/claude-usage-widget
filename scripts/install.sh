#!/bin/bash
# Builds and installs the Claude Usage edge widget for the current user.
# Safe to re-run: it replaces the app, keeps your settings, and restarts the widget.
set -euo pipefail
cd "$(dirname "$0")/.."

label="local.claudeusagewidget"
app="$HOME/Applications/ClaudeUsageWidget.app"
data_dir="$HOME/.claude/usage-widget"
feed="$data_dir/statusline.sh"
settings="$HOME/.claude/settings.json"
agent="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

echo "==> Building"
swift build -c release
bin="$(swift build -c release --show-bin-path)/ClaudeUsageWidget"

echo "==> Installing $app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/ClaudeUsageWidget"
cp packaging/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"

echo "==> Installing status-line feed $feed"
mkdir -p "$data_dir"
install -m 755 scripts/statusline.sh "$feed"

echo "==> Claude Code status line"
write_settings() { # jq filter
    local tmp
    tmp=$(mktemp "$settings.XXXXXX")
    jq --arg cmd "$feed" "$1" "$settings" >"$tmp"
    chmod "$(stat -f %Lp "$settings")" "$tmp"
    mv -f "$tmp" "$settings"
}
if [ ! -f "$settings" ]; then
    mkdir -p "$(dirname "$settings")"
    jq -n --arg cmd "$feed" '{statusLine: {type: "command", command: $cmd}}' >"$settings"
    chmod 600 "$settings"
    echo "    created $settings with the status line"
elif [ -z "$(jq -c '.statusLine // empty' "$settings")" ]; then
    cp -p "$settings" "$settings.bak-usage-widget"
    write_settings '.statusLine = {type: "command", command: $cmd}'
    echo "    added status line (backup: $settings.bak-usage-widget)"
elif [ "$(jq -r '.statusLine.command // empty' "$settings")" = "$feed" ]; then
    echo "    already configured"
else
    echo "    WARNING: you already have a different status line, so it was left alone."
    echo "    To feed the widget, pipe Claude Code's status JSON into: $feed"
fi

echo "==> Start at login ($agent)"
mkdir -p "$(dirname "$agent")"
cat >"$agent" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>ProgramArguments</key>
    <array>
        <string>$app/Contents/MacOS/ClaudeUsageWidget</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>ProcessType</key>
    <string>Interactive</string>
</dict>
</plist>
PLIST
launchctl bootout "$domain/$label" 2>/dev/null || true
for _ in $(seq 1 25); do
    launchctl print "$domain/$label" >/dev/null 2>&1 || break
    sleep 0.2
done
launchctl bootstrap "$domain" "$agent"

echo "==> Done. The tab is on the right edge of your main display."
echo "    Limits appear after your next message in Claude Code."
