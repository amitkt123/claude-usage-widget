#!/bin/bash
# Runs the whole test suite: Swift unit tests, then the status-line script tests.
set -u
cd "$(dirname "$0")/.."

# With only the Command Line Tools installed, SwiftPM sometimes omits the
# swift-testing macro plugin from the compile ("plugin for module
# 'TestingMacros' not found"). Pointing the compiler at it makes builds reliable.
args=()
plugins="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
[ -d "$plugins" ] && args=(-Xswiftc -plugin-path -Xswiftc "$plugins")

swift test "${args[@]}" 2>&1 | grep -vE 'ld: warning'
status=${PIPESTATUS[0]}
[ "$status" -ne 0 ] && exit "$status"
bash scripts/test_statusline.sh
