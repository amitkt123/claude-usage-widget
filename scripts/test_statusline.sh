#!/bin/bash
# Tests for scripts/statusline.sh. Runs against a throwaway data directory.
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

export CLAUDE_USAGE_WIDGET_DIR="$(mktemp -d)/usage-widget" # does not exist yet (case 6)
file="$CLAUDE_USAGE_WIDGET_DIR/limits.json"

# 1 + 6. Full input into a directory that does not exist yet.
out=$(echo '{"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":2000000000},"seven_day":{"used_percentage":18,"resets_at":2000500000}}}' | bash "$script")
check "full input stdout" "5h 42% · 7d 18%" "$out"
check "creates data dir and file" "yes" "$([ -f "$file" ] && echo yes || echo no)"
check "five_hour stored" "42" "$(jq -r '.rate_limits.five_hour.used_percentage' "$file" 2>/dev/null)"
check "updated_at is a number" "number" "$(jq -r '.updated_at | type' "$file" 2>/dev/null)"

# 2. Only seven_day present: five_hour must be kept from the previous file.
out=$(echo '{"rate_limits":{"seven_day":{"used_percentage":20,"resets_at":2000500000}}}' | bash "$script")
check "weekly-only stdout" "7d 20%" "$out"
check "five_hour kept" "42" "$(jq -r '.rate_limits.five_hour.used_percentage' "$file")"
check "seven_day updated" "20" "$(jq -r '.rate_limits.seven_day.used_percentage' "$file")"

# 3. No rate_limits: file untouched, empty output, exit 0.
cp "$file" "$file.before"
out=$(echo '{"model":{"id":"x"}}' | bash "$script"); status=$?
check "no rate_limits stdout" "" "$out"
check "no rate_limits exit" "0" "$status"
check "no rate_limits leaves file" "same" "$(cmp -s "$file" "$file.before" && echo same || echo changed)"

# 4. Empty and invalid stdin.
bash "$script" </dev/null >/dev/null; status=$?
check "empty stdin exit" "0" "$status"
check "empty stdin leaves file" "same" "$(cmp -s "$file" "$file.before" && echo same || echo changed)"
echo 'not json' | bash "$script" >/dev/null; status=$?
check "garbage stdin exit" "0" "$status"
check "garbage stdin leaves file" "same" "$(cmp -s "$file" "$file.before" && echo same || echo changed)"

# 5. Fractional percentages round half up.
out=$(echo '{"rate_limits":{"five_hour":{"used_percentage":42.6,"resets_at":2000000000}}}' | bash "$script")
check "fractional stdout" "5h 43%" "$out"

if [ $failures -ne 0 ]; then
    echo "statusline tests: $failures failed"
    exit 1
fi
echo "statusline tests: all passed"
