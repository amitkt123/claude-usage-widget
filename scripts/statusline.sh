#!/bin/bash
# Claude Code status-line command for the Claude Usage edge widget.
#
# Claude Code pipes its status JSON to this script whenever a session's status
# line redraws. The plan limits in it (rate_limits.five_hour / seven_day) are
# whatever that session last heard from Claude, but the JSON doesn't say which
# account they belong to, and an idle session keeps redrawing numbers it got
# before you switched accounts with /login. So limits are stored only right
# after a reply (the session's total API time has grown since it last ran),
# and they go under the account Claude Code is logged in with at that moment
# (oauthAccount.accountUuid in .claude.json). Each account keeps its own numbers
# in limits.json; a window missing from an update keeps that account's
# previous value.
#
# It prints a short status line and always exits 0, so bad input can never
# break Claude Code's status bar.
set -u

dir="${CLAUDE_USAGE_WIDGET_DIR:-$HOME/.claude/usage-widget}"
file="$dir/limits.json"
account_file="${CLAUDE_USAGE_WIDGET_ACCOUNT_FILE:-${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json}"
input=$(cat)

limits=$(printf '%s' "$input" | jq -c '.rate_limits | {five_hour, seven_day} | with_entries(select(.value != null))' 2>/dev/null)
if [ -z "$limits" ] || [ "$limits" = "{}" ]; then
    echo ""
    exit 0
fi

printf '%s' "$limits" | jq -r '[
    (.five_hour.used_percentage // empty | "5h \(round)%"),
    (.seven_day.used_percentage // empty | "7d \(round)%")
] | join(" · ")' 2>/dev/null

# Only a reply makes the numbers new. The session id becomes a file name, so it
# must be a plain id.
session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
api_ms=$(printf '%s' "$input" | jq -r '.cost.total_api_duration_ms // 0 | floor' 2>/dev/null)
case "$session" in '' | *[!A-Za-z0-9_-]*) exit 0 ;; esac
[[ "$api_ms" =~ ^[0-9]+$ ]] || exit 0
mark="$dir/sessions/$session"
last=$(cat "$mark" 2>/dev/null)
[[ "$last" =~ ^[0-9]+$ ]] || last=0
[ "$api_ms" -gt "$last" ] || exit 0
mkdir -p "$dir/sessions"
printf '%s\n' "$api_ms" >"$mark"

account=$(jq -r '.oauthAccount.accountUuid // empty' "$account_file" 2>/dev/null)
case "$account" in '' | *[!A-Za-z0-9_-]*) exit 0 ;; esac

# A file in the old single-account format has no "accounts" and is replaced.
previous=$(jq -c '.accounts // {}' "$file" 2>/dev/null)
[ -n "$previous" ] || previous='{}'
tmp=$(mktemp "$dir/.limits.XXXXXX")
if jq -n --argjson prev "$previous" --argjson new "$limits" --arg account "$account" --argjson now "$(date +%s)" \
    '{accounts: ($prev | .[$account] = {updated_at: $now, rate_limits: ((.[$account].rate_limits // {}) * $new)})}' \
    >"$tmp" 2>/dev/null; then
    mv -f "$tmp" "$file"
else
    rm -f "$tmp"
fi

# Forget sessions that haven't had a reply for over a week.
find "$dir/sessions" -type f -mtime +8 -delete 2>/dev/null
exit 0
