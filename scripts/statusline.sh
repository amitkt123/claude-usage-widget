#!/bin/bash
# Claude Code status-line command for the Claude Usage edge widget.
#
# Claude Code pipes its status JSON to this script. When that JSON carries
# plan limits (rate_limits.five_hour / rate_limits.seven_day), they are merged
# into limits.json for the widget to read. A block missing from this update
# keeps its previous value. The script prints a short status line and always
# exits 0, so a bad input can never break Claude Code's status bar.
set -u

dir="${CLAUDE_USAGE_WIDGET_DIR:-$HOME/.claude/usage-widget}"
file="$dir/limits.json"
input=$(cat)

limits=$(printf '%s' "$input" | jq -c '.rate_limits | {five_hour, seven_day} | with_entries(select(.value != null))' 2>/dev/null)

if [ -n "$limits" ] && [ "$limits" != "{}" ]; then
    mkdir -p "$dir"
    previous=$(jq -c '.rate_limits // {}' "$file" 2>/dev/null)
    [ -n "$previous" ] || previous='{}'
    tmp=$(mktemp "$dir/.limits.XXXXXX")
    if jq -n --argjson prev "$previous" --argjson new "$limits" --argjson now "$(date +%s)" \
        '{updated_at: $now, rate_limits: ($prev * $new)}' >"$tmp" 2>/dev/null; then
        mv -f "$tmp" "$file"
    else
        rm -f "$tmp"
    fi
    printf '%s' "$limits" | jq -r '[
        (.five_hour.used_percentage // empty | "5h \(round)%"),
        (.seven_day.used_percentage // empty | "7d \(round)%")
    ] | join(" · ")' 2>/dev/null
else
    echo ""
fi
exit 0
