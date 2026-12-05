#!/bin/bash
# Removes the Claude Usage edge widget, its login item, its data and its status line.
set -euo pipefail

label="local.claudeusagewidget"
app="$HOME/Applications/ClaudeUsageWidget.app"
data_dir="$HOME/.claude/usage-widget"
feed="$data_dir/statusline.sh"
settings="$HOME/.claude/settings.json"
agent="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$agent"
rm -rf "$app"

if [ -f "$settings" ] && [ "$(jq -r '.statusLine.command // empty' "$settings")" = "$feed" ]; then
    tmp=$(mktemp "$settings.XXXXXX")
    jq 'del(.statusLine)' "$settings" >"$tmp"
    chmod "$(stat -f %Lp "$settings")" "$tmp"
    mv -f "$tmp" "$settings"
    echo "Removed the widget's status line from $settings"
fi

rm -rf "$data_dir"
echo "Claude Usage widget uninstalled."
