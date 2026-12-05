#!/bin/bash
# Runs the whole test suite. Retries `swift test` once, and only when the
# Command Line Tools hit their intermittent "TestingMacros plugin not found" flake.
set -u
cd "$(dirname "$0")/.."
log=$(mktemp)
swift test >"$log" 2>&1
status=$?
if [ $status -ne 0 ] && grep -q "plugin for module 'TestingMacros' not found" "$log"; then
    echo "(retrying swift test after TestingMacros plugin flake)"
    swift test >"$log" 2>&1
    status=$?
fi
grep -vE 'ld: warning' "$log"
rm -f "$log"
[ $status -ne 0 ] && exit $status
if [ -f scripts/test_statusline.sh ]; then
    bash scripts/test_statusline.sh || exit $?
fi
exit 0
