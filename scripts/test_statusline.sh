#!/bin/bash
# Tests for scripts/statusline.sh. Runs against a throwaway data directory and
# a throwaway stand-in for Claude Code's ~/.claude.json.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/statusline.sh"
failures=0

check() { # name, expected, actual
    if [ "$2" == "$3" ]; then
        echo "PASS $1"
    else
        echo "FAIL $1: expected [$2] got [$3]"
        failures=$((failures + 1))
    fi
}

tmp="$(mktemp -d)"
export CLAUDE_USAGE_WIDGET_DIR="$tmp/usage-widget" # does not exist yet
export CLAUDE_USAGE_WIDGET_ACCOUNT_FILE="$tmp/claude.json"
file="$CLAUDE_USAGE_WIDGET_DIR/limits.json"

login() { # account id; empty means logged out
    if [ -n "$1" ]; then
        printf '{"numStartups":3,"oauthAccount":{"accountUuid":"%s","emailAddress":"%s@example.com"}}' "$1" "$1" \
            >"$CLAUDE_USAGE_WIDGET_ACCOUNT_FILE"
    else
        echo '{"numStartups":3}' >"$CLAUDE_USAGE_WIDGET_ACCOUNT_FILE"
    fi
}

render() { # session id, total API time in ms, rate_limits JSON; prints the status line
    printf '{"session_id":"%s","cost":{"total_api_duration_ms":%s},"rate_limits":%s}' "$1" "$2" "$3" | bash "$script"
}

stored() { # account id, path inside that account's entry
    jq -r --arg a "$1" ".accounts[\$a]$2 // \"none\"" "$file" 2>/dev/null
}

snapshot() { cp "$file" "$file.before"; }
unchanged() { cmp -s "$file" "$file.before" && echo same || echo changed; }

A_LIMITS='{"five_hour":{"used_percentage":42,"resets_at":2000000000},"seven_day":{"used_percentage":18,"resets_at":2000500000}}'
B_LIMITS='{"five_hour":{"used_percentage":7,"resets_at":2000003600},"seven_day":{"used_percentage":63,"resets_at":2000600000}}'

# 1. A reply on account A, into a data folder that does not exist yet.
login acct-a
out=$(render s1 1000 "$A_LIMITS")
check "reply stdout" "5h 42% · 7d 18%" "$out"
check "A session stored" "42" "$(stored acct-a .rate_limits.five_hour.used_percentage)"
check "A weekly stored" "18" "$(stored acct-a .rate_limits.seven_day.used_percentage)"
check "A updated_at is a number" "number" "$(stored acct-a '.updated_at | type')"

# 2. The user logs in to account B. Session s1 redraws its status line with the
#    numbers it still holds from account A, with no new reply: nothing is stored.
login acct-b
snapshot
out=$(render s1 1000 "$A_LIMITS")
check "redraw stdout still shows the session's numbers" "5h 42% · 7d 18%" "$out"
check "redraw after login switch stores nothing" "same" "$(unchanged)"
check "B has no numbers yet" "none" "$(stored acct-b .rate_limits)"

# 3. A new session's first status line, before its first reply: nothing stored.
render s2 0 "$A_LIMITS" >/dev/null
check "no API time yet stores nothing" "same" "$(unchanged)"

# 4. A reply on account B goes to B only; A keeps its numbers.
render s2 800 "$B_LIMITS" >/dev/null
check "B session stored" "7" "$(stored acct-b .rate_limits.five_hour.used_percentage)"
check "B weekly stored" "63" "$(stored acct-b .rate_limits.seven_day.used_percentage)"
check "A untouched by B" "42" "$(stored acct-a .rate_limits.five_hour.used_percentage)"

# 4b. The flip-flop: idle session s1 redraws again with account A's cached
#     numbers while B is logged in. B's numbers must stay B's.
render s1 1000 "$A_LIMITS" >/dev/null
check "idle redraw leaves B session alone" "7" "$(stored acct-b .rate_limits.five_hour.used_percentage)"
check "idle redraw leaves B weekly alone" "63" "$(stored acct-b .rate_limits.seven_day.used_percentage)"

# 5. A B reply with only the weekly window keeps B's session window, never A's.
render s2 900 '{"seven_day":{"used_percentage":64,"resets_at":2000600000}}' >/dev/null
check "B weekly updated" "64" "$(stored acct-b .rate_limits.seven_day.used_percentage)"
check "B session kept" "7" "$(stored acct-b .rate_limits.five_hour.used_percentage)"

# 6. Back on account A, session s1 gets a reply: A updates, B is untouched.
login acct-a
render s1 1500 '{"five_hour":{"used_percentage":50,"resets_at":2000000000},"seven_day":{"used_percentage":19,"resets_at":2000500000}}' >/dev/null
check "A updated again" "50" "$(stored acct-a .rate_limits.five_hour.used_percentage)"
check "B untouched by A" "7" "$(stored acct-b .rate_limits.five_hour.used_percentage)"

# 7. Logged out (no oauthAccount): a reply can't be attributed, so nothing is stored.
login ""
snapshot
render s1 2000 "$A_LIMITS" >/dev/null
check "logged out stores nothing" "same" "$(unchanged)"
rm -f "$CLAUDE_USAGE_WIDGET_ACCOUNT_FILE"
render s1 2100 "$A_LIMITS" >/dev/null
check "missing account file stores nothing" "same" "$(unchanged)"

# 8. A session id that isn't a plain id is never used as a path.
login acct-a
out=$(render '../escape' 5000 "$A_LIMITS")
check "odd session id stdout" "5h 42% · 7d 18%" "$out"
check "odd session id stores nothing" "same" "$(unchanged)"
check "odd session id writes no file" "none" "$(ls "$CLAUDE_USAGE_WIDGET_DIR/escape" "$tmp/escape" 2>/dev/null || echo none)"

# 9. No session id at all: the status line still prints, nothing is stored.
out=$(printf '{"cost":{"total_api_duration_ms":9000},"rate_limits":%s}' "$A_LIMITS" | bash "$script")
check "no session id stdout" "5h 42% · 7d 18%" "$out"
check "no session id stores nothing" "same" "$(unchanged)"

# 10. A file in the old format (one unattributed set of numbers) is replaced by
#     the per-account format on the next reply; its numbers are dropped.
echo '{"updated_at":1,"rate_limits":{"five_hour":{"used_percentage":99,"resets_at":2000000000}}}' >"$file"
render s1 2500 "$A_LIMITS" >/dev/null
check "old top-level numbers dropped" "none" "$(jq -r '.rate_limits // "none"' "$file")"
check "A stored over old format" "42" "$(stored acct-a .rate_limits.five_hour.used_percentage)"

# 11. No rate_limits, empty or invalid stdin: empty status line, exit 0, file untouched.
snapshot
out=$(echo '{"session_id":"s1","cost":{"total_api_duration_ms":99999},"model":{"id":"x"}}' | bash "$script"); status=$?
check "no rate_limits stdout" "" "$out"
check "no rate_limits exit" "0" "$status"
check "no rate_limits leaves file" "same" "$(unchanged)"
bash "$script" </dev/null >/dev/null; status=$?
check "empty stdin exit" "0" "$status"
check "empty stdin leaves file" "same" "$(unchanged)"
echo 'not json' | bash "$script" >/dev/null; status=$?
check "garbage stdin exit" "0" "$status"
check "garbage stdin leaves file" "same" "$(unchanged)"

# 12. Fractional percentages round half up.
out=$(render s1 3000 '{"five_hour":{"used_percentage":42.6,"resets_at":2000000000}}')
check "fractional stdout" "5h 43%" "$out"

rm -rf "$tmp"
if [ $failures -ne 0 ]; then
    echo "statusline tests: $failures failed"
    exit 1
fi
echo "statusline tests: all passed"
